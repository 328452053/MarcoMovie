#!/usr/bin/env python3
# Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
"""Real Node.js verification suite for V10 iOS-scoped CatPaw runtime patches."""

from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import unittest

IOS_DIR = Path(__file__).resolve().parent
if str(IOS_DIR) not in sys.path:
    sys.path.insert(0, str(IOS_DIR))

import prepare_ios  # noqa: E402

CATPAW_DIR = IOS_DIR / "Sources" / "MarcoIOSCore" / "Resources" / "catpaw"


# Shared Node.js helpers to construct valid stored ZIP archives and minimal valid DEX binaries
# without any external packages, so every test exercises the real patched .cjs modules end-to-end.
_NODE_COMMON_HELPERS = r"""
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const vm = require('node:vm');

const catpawDir = process.argv[1];
const guardMod = require(path.join(catpawDir, 'drpy-guard-extractor.cjs'));

function buildStoredZip(entries) {
  const localParts = [];
  const centralParts = [];
  let offset = 0;
  for (const { name, data } of entries) {
    const nameBuf = Buffer.from(name, 'utf8');
    const body = Buffer.isBuffer(data) ? data : Buffer.from(data);
    const crc = guardMod.crc32(body) >>> 0;

    const local = Buffer.alloc(30 + nameBuf.length);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4);
    local.writeUInt16LE(0, 6);
    local.writeUInt16LE(0, 8);
    local.writeUInt16LE(0, 10);
    local.writeUInt16LE(0, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(body.length, 18);
    local.writeUInt32LE(body.length, 22);
    local.writeUInt16LE(nameBuf.length, 26);
    local.writeUInt16LE(0, 28);
    nameBuf.copy(local, 30);

    const central = Buffer.alloc(46 + nameBuf.length);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(20, 4);
    central.writeUInt16LE(20, 6);
    central.writeUInt16LE(0, 8);
    central.writeUInt16LE(0, 10);
    central.writeUInt16LE(0, 12);
    central.writeUInt16LE(0, 14);
    central.writeUInt32LE(crc, 16);
    central.writeUInt32LE(body.length, 20);
    central.writeUInt32LE(body.length, 24);
    central.writeUInt16LE(nameBuf.length, 28);
    central.writeUInt16LE(0, 30);
    central.writeUInt16LE(0, 32);
    central.writeUInt16LE(0, 34);
    central.writeUInt16LE(0, 36);
    central.writeUInt32LE(0, 38);
    central.writeUInt32LE(offset, 42);
    nameBuf.copy(central, 46);

    localParts.push(local, body);
    centralParts.push(central);
    offset += local.length + body.length;
  }

  const centralBuf = Buffer.concat(centralParts);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(0, 4);
  eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(entries.length, 8);
  eocd.writeUInt16LE(entries.length, 10);
  eocd.writeUInt32LE(centralBuf.length, 12);
  eocd.writeUInt32LE(offset, 16);
  eocd.writeUInt16LE(0, 20);
  return Buffer.concat([...localParts, centralBuf, eocd]);
}

function encodeUleb128(value) {
  const bytes = [];
  let v = value >>> 0;
  do {
    let b = v & 0x7f;
    v >>>= 7;
    if (v !== 0) b |= 0x80;
    bytes.push(b);
  } while (v !== 0);
  return Buffer.from(bytes);
}

function packShortTable(paddingCount, entries) {
  const values = [];
  for (let i = 0; i < paddingCount; i++) values.push(0x1357 ^ i);
  const placements = [];
  for (const item of entries) {
    const start = values.length;
    const mask = item.mask & 0xffff;
    for (let i = 0; i < item.value.length; i++) {
      values.push((item.value.charCodeAt(i) ^ mask) & 0xffff);
    }
    placements.push({
      method: item.method || '<init>',
      start,
      len: item.value.length,
      mask
    });
    values.push(0x2468);
  }
  return { values, placements };
}

function buildSyntheticDex(classSpecs) {
  const stringList = [];
  const stringMap = new Map();
  const internString = s => {
    if (!stringMap.has(s)) {
      stringMap.set(s, stringList.length);
      stringList.push(s);
    }
    return stringMap.get(s);
  };

  const typeList = [];
  const typeMap = new Map();
  const internType = desc => {
    if (!typeMap.has(desc)) {
      const sIdx = internString(desc);
      typeMap.set(desc, typeList.length);
      typeList.push(sIdx);
    }
    return typeMap.get(desc);
  };

  // Base descriptors & prototypes
  internString('V');
  internString('L');
  const tVoid = internType('V');
  const tInt = internType('I');
  const tShortArr = internType('[S');
  const tString = internType('Ljava/lang/String;');
  const tHelper = internType('Lcom/marco/test/XorUtil;');
  const sClinit = internString('<clinit>');
  const sDecode = internString('dec');
  const sShortyVoid = internString('V');
  const sShortyDecode = internString('LLIII');

  // Proto 0: V()
  // Proto 1: Ljava/lang/String;([S,I,I,I)
  const protos = [
    { shortyIdx: sShortyVoid, retTypeIdx: tVoid, paramTypes: [] },
    { shortyIdx: sShortyDecode, retTypeIdx: tString, paramTypes: [tShortArr, tInt, tInt, tInt] }
  ];

  const fields = [];
  const methods = [
    { clsTypeIdx: tHelper, protoIdx: 1, nameIdx: sDecode } // method_idx 0 = XOR decoder
  ];

  // Prepare per-class fields, methods, and code items
  const builtClasses = [];
  for (const spec of classSpecs) {
    const clsTypeIdx = internType(spec.name);
    let shortFieldIdx = -1;
    const directMethods = [];

    if (spec.shortValues && spec.shortValues.length) {
      const fNameIdx = internString(spec.shortFieldName || 'short');
      shortFieldIdx = fields.length;
      fields.push({ clsTypeIdx, typeIdx: tShortArr, nameIdx: fNameIdx });

      const cnt = spec.shortValues.length;
      const units = [
        0x0026, 6, 0,                  // fill-array-data v0, +6
        0x0069, shortFieldIdx,         // sput-object v0, field
        0x000e,                        // return-void
        0x0300, 2, cnt & 0xffff, (cnt >>> 16) & 0xffff,
        ...spec.shortValues
      ];
      const clinitMethodIdx = methods.length;
      methods.push({ clsTypeIdx, protoIdx: 0, nameIdx: sClinit });
      directMethods.push({ methodIdx: clinitMethodIdx, units });
    }

    for (const mSpec of (spec.methods || [])) {
      const mNameIdx = internString(mSpec.name);
      const mIdx = methods.length;
      methods.push({ clsTypeIdx, protoIdx: 0, nameIdx: mNameIdx });
      const units = [];
      if (mSpec.xorCalls && mSpec.xorCalls.length) {
        assert.ok(shortFieldIdx >= 0, 'xorCalls require shortValues on class');
        units.push(0x0062, shortFieldIdx); // sget-object v0, field
        for (const call of mSpec.xorCalls) {
          units.push((1 << 8) | 0x14, call.start & 0xffff, (call.start >>> 16) & 0xffff);
          units.push((2 << 8) | 0x14, call.len & 0xffff, (call.len >>> 16) & 0xffff);
          units.push((3 << 8) | 0x14, call.mask & 0xffff, (call.mask >>> 16) & 0xffff);
          units.push((4 << 12) | 0x71, 0, 0x3210); // invoke-static {v0,v1,v2,v3}, method 0
        }
      }
      for (const plain of (mSpec.plainStrings || [])) {
        const sIdx = internString(plain);
        units.push((4 << 8) | 0x1a, sIdx); // const-string v4, sIdx
      }
      units.push(0x000e); // return-void
      directMethods.push({ methodIdx: mIdx, units });
    }

    builtClasses.push({ clsTypeIdx, shortFieldIdx, directMethods });
  }

  // Layout sections sequentially after 112-byte header
  const headerSize = 112;
  const stringIdsOff = headerSize;
  const typeIdsOff = stringIdsOff + stringList.length * 4;
  const protoIdsOff = typeIdsOff + typeList.length * 4;
  const fieldIdsOff = protoIdsOff + protos.length * 12;
  const methodIdsOff = fieldIdsOff + fields.length * 8;
  const classDefsOff = methodIdsOff + methods.length * 8;
  let cursor = classDefsOff + builtClasses.length * 32;

  const dataChunks = [];
  const align4 = () => {
    const pad = (4 - (cursor % 4)) % 4;
    if (pad) {
      dataChunks.push(Buffer.alloc(pad));
      cursor += pad;
    }
  };
  const appendData = buf => {
    const off = cursor;
    dataChunks.push(buf);
    cursor += buf.length;
    return off;
  };

  // Parameter type_list for proto 1
  align4();
  const proto1Params = Buffer.alloc(4 + protos[1].paramTypes.length * 2);
  proto1Params.writeUInt32LE(protos[1].paramTypes.length, 0);
  protos[1].paramTypes.forEach((t, i) => proto1Params.writeUInt16LE(t, 4 + i * 2));
  const proto1ParamsOff = appendData(proto1Params);

  // String data items
  const stringDataOffs = [];
  for (const s of stringList) {
    const raw = Buffer.from(s, 'utf8');
    const item = Buffer.concat([encodeUleb128(s.length), raw, Buffer.from([0])]);
    stringDataOffs.push(appendData(item));
  }

  // Code items + class_data items
  const classDataOffs = [];
  for (const cls of builtClasses) {
    const encodedMethods = [];
    for (const dm of cls.directMethods) {
      align4();
      const codeBuf = Buffer.alloc(16 + dm.units.length * 2);
      codeBuf.writeUInt16LE(5, 0);  // registers_size
      codeBuf.writeUInt16LE(0, 2);  // ins_size
      codeBuf.writeUInt16LE(4, 4);  // outs_size
      codeBuf.writeUInt16LE(0, 6);  // tries_size
      codeBuf.writeUInt32LE(0, 8);  // debug_info_off
      codeBuf.writeUInt32LE(dm.units.length, 12);
      for (let i = 0; i < dm.units.length; i++) {
        codeBuf.writeUInt16LE(dm.units[i] & 0xffff, 16 + i * 2);
      }
      const codeOff = appendData(codeBuf);
      encodedMethods.push({ methodIdx: dm.methodIdx, codeOff });
    }

    const parts = [
      encodeUleb128(cls.shortFieldIdx >= 0 ? 1 : 0), // static_fields_size
      encodeUleb128(0),                              // instance_fields_size
      encodeUleb128(encodedMethods.length),          // direct_methods_size
      encodeUleb128(0)                               // virtual_methods_size
    ];
    if (cls.shortFieldIdx >= 0) {
      parts.push(encodeUleb128(cls.shortFieldIdx), encodeUleb128(0x0008));
    }
    let prevMethodIdx = 0;
    for (const em of encodedMethods) {
      parts.push(
        encodeUleb128(em.methodIdx - prevMethodIdx),
        encodeUleb128(0x0001),
        encodeUleb128(em.codeOff)
      );
      prevMethodIdx = em.methodIdx;
    }
    classDataOffs.push(appendData(Buffer.concat(parts)));
  }

  align4();
  const totalSize = cursor;
  const dex = Buffer.alloc(totalSize);

  // Header
  dex.write('dex\n035\0', 0, 'latin1');
  dex.writeUInt32LE(totalSize, 32);
  dex.writeUInt32LE(headerSize, 36);
  dex.writeUInt32LE(0x12345678, 40);
  dex.writeUInt32LE(stringList.length, 56);
  dex.writeUInt32LE(stringIdsOff, 60);
  dex.writeUInt32LE(typeList.length, 64);
  dex.writeUInt32LE(typeIdsOff, 68);
  dex.writeUInt32LE(protos.length, 72);
  dex.writeUInt32LE(protoIdsOff, 76);
  dex.writeUInt32LE(fields.length, 80);
  dex.writeUInt32LE(fields.length ? fieldIdsOff : 0, 84);
  dex.writeUInt32LE(methods.length, 88);
  dex.writeUInt32LE(methodIdsOff, 92);
  dex.writeUInt32LE(builtClasses.length, 96);
  dex.writeUInt32LE(classDefsOff, 100);

  stringDataOffs.forEach((off, i) => dex.writeUInt32LE(off, stringIdsOff + i * 4));
  typeList.forEach((sIdx, i) => dex.writeUInt32LE(sIdx, typeIdsOff + i * 4));
  protos.forEach((pr, i) => {
    const p = protoIdsOff + i * 12;
    dex.writeUInt32LE(pr.shortyIdx, p);
    dex.writeUInt32LE(pr.retTypeIdx, p + 4);
    dex.writeUInt32LE(i === 1 ? proto1ParamsOff : 0, p + 8);
  });
  fields.forEach((fl, i) => {
    const p = fieldIdsOff + i * 8;
    dex.writeUInt16LE(fl.clsTypeIdx, p);
    dex.writeUInt16LE(fl.typeIdx, p + 2);
    dex.writeUInt32LE(fl.nameIdx, p + 4);
  });
  methods.forEach((mt, i) => {
    const p = methodIdsOff + i * 8;
    dex.writeUInt16LE(mt.clsTypeIdx, p);
    dex.writeUInt16LE(mt.protoIdx, p + 2);
    dex.writeUInt32LE(mt.nameIdx, p + 4);
  });
  builtClasses.forEach((cls, i) => {
    const p = classDefsOff + i * 32;
    dex.writeUInt32LE(cls.clsTypeIdx, p);
    dex.writeUInt32LE(classDataOffs[i], p + 24);
  });

  let writePos = classDefsOff + builtClasses.length * 32;
  for (const chunk of dataChunks) {
    chunk.copy(dex, writePos);
    writePos += chunk.length;
  }

  const sha1 = crypto.createHash('sha1').update(dex.subarray(32)).digest();
  sha1.copy(dex, 12);
  dex.writeUInt32LE(guardMod.adler32(dex.subarray(12)) >>> 0, 8);
  return dex;
}

function wrapDexAsFtyGuardJar(dexBytes, extraEntries = []) {
  const innerZip = buildStoredZip([{ name: 'classes.dex', data: dexBytes }]);
  const guardPayload = guardMod.unwrapGuard(innerZip);
  return buildStoredZip([{ name: 'assets/ftyshinidie.guard', data: guardPayload }, ...extraEntries]);
}
"""


class V10CatPawPatchesNodeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if shutil.which("node") is None:
            raise unittest.SkipTest("node binary not available on PATH")
        prepare_ios.sync_catpaw_assets()

    def _run_node(self, script_body: str) -> dict:
        full_script = _NODE_COMMON_HELPERS + "\n" + script_body
        proc = subprocess.run(
            ["node", "-e", full_script, str(CATPAW_DIR)],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        if proc.returncode != 0:
            self.fail(
                f"Node verification script failed (rc={proc.returncode}):\n"
                f"STDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
            )
        lines = [line.strip() for line in proc.stdout.splitlines() if line.strip()]
        self.assertTrue(lines, "Expected JSON result line from Node verification script")
        return json.loads(lines[-1])

    def test_01_guard_extractor_max_mask_and_anti_offset_fallbacks(self) -> None:
        script = r"""
const guardSrc = fs.readFileSync(path.join(catpawDir, 'drpy-guard-extractor.cjs'), 'utf8');
assert.ok(guardSrc.startsWith('/* MARCO_IOS_CATPAW_PATCHED_V1 */'), 'Missing MARCO_IOS_CATPAW_PATCHED_V1 marker');
assert.ok(guardMod.MAX >= 48 * 1024 * 1024, 'MAX ceiling must be >= 48MB');

// 1. deriveFtyNativeMask on synthetic 110000-byte ELF64 with unknown SHA and PT_LOAD mapping
const elfSize = 110000;
const elf = Buffer.alloc(elfSize, 0x00);
// ELF64 LE header
elf[0] = 0x7f; elf[1] = 0x45; elf[2] = 0x4c; elf[3] = 0x46;
elf[4] = 2; elf[5] = 1; elf[6] = 1;
elf.writeBigUInt64LE(64n, 32); // e_phoff = 64
elf.writeUInt16LE(56, 54);     // e_phentsize = 56
elf.writeUInt16LE(1, 56);      // e_phnum = 1
// PT_LOAD covering [0, elfSize)
const ph = 64;
elf.writeUInt32LE(1, ph);                  // p_type = PT_LOAD
elf.writeBigUInt64LE(0n, ph + 8);          // p_offset = 0
elf.writeBigUInt64LE(0n, ph + 16);         // p_vaddr = 0
elf.writeBigUInt64LE(BigInt(elfSize), ph + 32); // p_filesz

const expectedKey = 'MarcoKey2026V';
assert.equal(expectedKey.length, 13);
const expectedMask = 0x5a;
for (let i = 0; i < 13; i++) {
  elf[0x19198 + i] = expectedKey.charCodeAt(i) ^ expectedMask;
}
const derivedMask = guardMod.deriveFtyNativeMask(elf);
assert.equal(derivedMask, expectedMask, 'deriveFtyNativeMask must recover exact 0x5A mask');
const recoveredKey = Buffer.from(
  Array.from({ length: 13 }, (_, i) => elf[0x19198 + i] ^ derivedMask)
).toString('ascii');
assert.equal(recoveredKey, expectedKey, 'XORing ELF slice with derived mask must recover exact 13-byte ASCII key');

// 2. appgz-v1 anti-offset semantic fallback with shifted short[] offsets and PEM-wrapped RSA keys
const privBody = 'MIIE' + 'A'.repeat(620);
const pubBody = 'MIIBIj' + 'B'.repeat(210);
const pemPriv = ['-----BEG', 'IN RSA PRIVA', 'TE KEY-----\n', privBody, '\n-----EN', 'D RSA PRIVA', 'TE KEY-----'].join('');
const pemPub = ['-----BEG', 'IN PUB', 'LIC KEY-----\n', pubBody, '\n-----EN', 'D PUB', 'LIC KEY-----'].join('');
const appgzSig = 'sig_suffix_token_0123456789_abcdefgh';
const appgzUtdid = 'utdid_key_token_0123456789_abcdefghijklmnopq';

const appgzPack = packShortTable(9, [
  { method: '<init>', value: 'https://appgz.marco.test', mask: 0x31 },
  { method: '<init>', value: pemPriv, mask: 0x32 },
  { method: '<init>', value: pemPub, mask: 0x33 },
  { method: '<init>', value: 'okhttp/4.12.0', mask: 0x34 },
  { method: '<init>', value: 'com.marco.appgzdemo', mask: 0x35 },
  { method: '<init>', value: '2.4.1', mask: 0x36 },
  { method: '<init>', value: '2.4.2', mask: 0x37 },
  { method: '<init>', value: '202601', mask: 0x38 },
  { method: '<init>', value: appgzSig, mask: 0x39 },
  { method: '<init>', value: appgzUtdid, mask: 0x3a }
]);
const appgzDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/Appgz;',
    shortValues: appgzPack.values,
    methods: [{ name: '<init>', xorCalls: appgzPack.placements }]
  }
]);
const appgzJar = wrapDexAsFtyGuardJar(appgzDex);
const appgzCfg = guardMod.extractKnownPlugin(appgzJar, 'appgz-v1');
assert.equal(appgzCfg.origin, 'https://appgz.marco.test');
assert.equal(appgzCfg.privateKey, privBody);
assert.equal(appgzCfg.publicKey, pubBody);
assert.equal(appgzCfg.signatureSuffix, appgzSig);
assert.equal(appgzCfg.utdidKey, appgzUtdid);
assert.equal(appgzCfg.headers['User-Agent'], 'okhttp/4.12.0');
assert.equal(appgzCfg.headers['PackageName'], 'com.marco.appgzdemo');
assert.equal(appgzCfg.headers['Version'], '2.4.1');
assert.equal(appgzCfg.headers['Ver'], '2.4.2');
assert.equal(appgzCfg.headers['code'], '202601');

// 3. bttwoo-v1 anti-offset semantic fallback with origin shifted from 0:23 to 5:25 and shifted helper UA
const bttOrigin = 'https://bttwoo.marco.test';
const bttPlayKey = 'BttPlayKey0123456789';
const bttUa = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) MarcoTest/1.0';
const bttPack = packShortTable(5, [
  { method: '<init>', value: bttOrigin, mask: 0x41 },
  { method: 'encodePlayKey', value: bttPlayKey, mask: 0x42 }
]);
const bttHdrPack = packShortTable(7, [
  { method: 'headers', value: bttUa, mask: 0x43 }
]);
const bttDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/Bttwoo;',
    shortValues: bttPack.values,
    methods: [
      { name: '<init>', xorCalls: bttPack.placements.filter(p => p.method === '<init>') },
      { name: 'encodePlayKey', xorCalls: bttPack.placements.filter(p => p.method === 'encodePlayKey') }
    ]
  },
  {
    name: 'Lcom/github/catvod/spider/merge/z/Hdr;',
    shortValues: bttHdrPack.values,
    methods: [{ name: 'headers', xorCalls: bttHdrPack.placements }]
  }
]);
const bttJar = wrapDexAsFtyGuardJar(bttDex);
const bttCfg = guardMod.extractKnownPlugin(bttJar, 'bttwoo-v1');
assert.equal(bttCfg.origin, 'https://bttwoo.marco.test/');
assert.equal(bttCfg.playKey, bttPlayKey);
assert.equal(bttCfg.userAgent, bttUa);

console.log(JSON.stringify({ ok: true, derivedMask, appgzOrigin: appgzCfg.origin, bttOrigin: bttCfg.origin }));
"""
        res = self._run_node(script)
        self.assertTrue(res["ok"])
        self.assertEqual(res["derivedMask"], 0x5A)

    def test_02_fty_extractor_shifted_triples_and_fuzzy_class_fallback(self) -> None:
        script = r"""
const ftySrc = fs.readFileSync(path.join(catpawDir, 'drpy-fty-extractor.cjs'), 'utf8');
assert.ok(ftySrc.startsWith('/* MARCO_IOS_CATPAW_PATCHED_V1 */'), 'Missing MARCO_IOS_CATPAW_PATCHED_V1 marker');
const ftyMod = require(path.join(catpawDir, 'drpy-fty-extractor.cjs'));

// 1. nmyswv-v1 (shifted defaultHost + fuzzy lowercase class name resolution)
const nmysPack = packShortTable(17, [
  { method: '<init>', value: 'https://nmyswv.marco.test', mask: 0x29 }
]);
const nmysDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/nmyswv;',
    shortValues: nmysPack.values,
    methods: [{ name: '<init>', xorCalls: nmysPack.placements }]
  }
]);
const nmysRes = ftyMod.extractFty(wrapDexAsFtyGuardJar(nmysDex), 'nmyswv-v1', '');
assert.equal(nmysRes.defaultHost, 'https://nmyswv.marco.test');
assert.equal(nmysRes.origin, 'https://nmyswv.marco.test');

// 2. jpys-v1 (shifted defaultHost, signSuffix, userAgent)
const jpysUa = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 MarcoJpysTest/1.0';
const jpysSign = 'JpysSignSuffixToken0123456789ABCDEFGHIJK';
const jpysPack = packShortTable(13, [
  { method: '<init>', value: 'https://jpys.marco.test', mask: 0x51 },
  { method: 'sign', value: jpysSign, mask: 0x52 },
  { method: 'headers', value: jpysUa, mask: 0x53 }
]);
const jpysDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/Jpys;',
    shortValues: jpysPack.values,
    methods: [
      { name: '<init>', xorCalls: jpysPack.placements.filter(p => p.method === '<init>') },
      { name: 'sign', xorCalls: jpysPack.placements.filter(p => p.method === 'sign') },
      { name: 'headers', xorCalls: jpysPack.placements.filter(p => p.method === 'headers') }
    ]
  }
]);
const jpysRes = ftyMod.extractFty(wrapDexAsFtyGuardJar(jpysDex), 'jpys-v1', '');
assert.equal(jpysRes.defaultHost, 'https://jpys.marco.test');
assert.equal(jpysRes.signSuffix, jpysSign);
assert.equal(jpysRes.userAgent, jpysUa);

// 3. appsx-v1 (shifted defaultVerStr, defaultPath, qijiPath, vodPath, uaOk310, uaOk314)
const appsxPack = packShortTable(19, [
  { method: '<init>', value: '3.2.1', mask: 0x61 },
  { method: '<init>', value: '/api.php/app/index', mask: 0x62 },
  { method: '<init>', value: '/api.php/qijiappapi', mask: 0x63 },
  { method: '<init>', value: '/api.php/vod', mask: 0x64 },
  { method: '<init>', value: 'okhttp/3.10.0', mask: 0x65 },
  { method: '<init>', value: 'okhttp/3.14.9', mask: 0x66 }
]);
const appsxDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/AppSx;',
    shortValues: appsxPack.values,
    methods: [{ name: '<init>', xorCalls: appsxPack.placements }]
  }
]);
const appsxRes = ftyMod.extractFty(wrapDexAsFtyGuardJar(appsxDex), 'appsx-v1', 'https://appsx.marco.test');
assert.equal(appsxRes.defaultVerStr, '3.2.1');
assert.equal(appsxRes.qijiPath, '/api.php/qijiappapi');
assert.equal(appsxRes.vodPath, '/api.php/vod');
assert.ok(appsxRes.uaOk310.startsWith('okhttp/'));
assert.equal(appsxRes.origin, 'https://appsx.marco.test');

// 4. jumitv-v1 (shifted scheme, apiPort, rc4Key, detailPath, searchPath, userAgent)
const jumiPack = packShortTable(23, [
  { method: '<init>', value: 'https://', mask: 0x71 },
  { method: '<init>', value: ':8443', mask: 0x72 },
  { method: '<init>', value: '/api/v1/jumi_base', mask: 0x73 },
  { method: '<init>', value: ':8443/play/stream', mask: 0x74 },
  { method: '<init>', value: 'JumiRc4K9', mask: 0x75 },
  { method: '<init>', value: 'okhttp/4.12.0', mask: 0x76 },
  { method: '<init>', value: '/api/v1/detail/info', mask: 0x77 },
  { method: '<init>', value: '/api/v1/search/list', mask: 0x78 }
]);
const jumiDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/JumiTv;',
    shortValues: jumiPack.values,
    methods: [{ name: '<init>', xorCalls: jumiPack.placements }]
  }
]);
const jumiRes = ftyMod.extractFty(wrapDexAsFtyGuardJar(jumiDex), 'jumitv-v1', 'https://jumitv.marco.test');
assert.equal(jumiRes.scheme, 'https://');
assert.equal(jumiRes.apiPort, ':8443');
assert.equal(jumiRes.rc4Key, 'JumiRc4K9');
assert.equal(jumiRes.userAgent, 'okhttp/4.12.0');
assert.equal(jumiRes.detailPath, '/api/v1/detail/info');
assert.equal(jumiRes.searchPath, '/api/v1/search/list');

// 5. hmys-v1 (shifted aesKey, aesIv1, aesIv2, defaultInitUrl, packageName, uaOk412)
const hmysPack = packShortTable(11, [
  { method: '<init>', value: '0123456789abcdef0123456789abcdef', mask: 0x81 },
  { method: '<init>', value: 'iv1_0123456789ab', mask: 0x82 },
  { method: '<init>', value: 'iv2_0123456789ab', mask: 0x83 },
  { method: '<init>', value: 'https://hmys-init.marco.test/v1/cfg', mask: 0x84 },
  { method: '<init>', value: 'https://hmys-v2.marco.test/v2/cfg/init', mask: 0x85 },
  { method: '<init>', value: 'com.marco.hmysdemo', mask: 0x86 },
  { method: '<init>', value: 'okhttp/4.12.0', mask: 0x87 }
]);
const hmysDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/Hmys;',
    shortValues: hmysPack.values,
    methods: [{ name: '<init>', xorCalls: hmysPack.placements }]
  }
]);
const hmysRes = ftyMod.extractFty(wrapDexAsFtyGuardJar(hmysDex), 'hmys-v1', '');
assert.equal(hmysRes.aesKey, '0123456789abcdef0123456789abcdef');
assert.equal(hmysRes.packageName, 'com.marco.hmysdemo');
assert.equal(hmysRes.uaOk412, 'okhttp/4.12.0');
assert.ok(
  hmysRes.defaultInitUrl === 'https://hmys-init.marco.test/v1/cfg' ||
  hmysRes.defaultInitUrl === 'https://hmys-v2.marco.test/v2/cfg/init'
);

console.log(JSON.stringify({ ok: true, testedAdapters: ['nmyswv-v1', 'jpys-v1', 'appsx-v1', 'jumitv-v1', 'hmys-v1'] }));
"""
        res = self._run_node(script)
        self.assertTrue(res["ok"])
        self.assertEqual(len(res["testedAdapters"]), 5)

    def test_03_wex_extractor_accepts_ftyshinidie_guard_without_wexguard_so(self) -> None:
        script = r"""
const wexSrc = fs.readFileSync(path.join(catpawDir, 'drpy-wex-extractor.cjs'), 'utf8');
assert.ok(wexSrc.startsWith('/* MARCO_IOS_CATPAW_PATCHED_V1 */'), 'Missing MARCO_IOS_CATPAW_PATCHED_V1 marker');
const wexMod = require(path.join(catpawDir, 'drpy-wex-extractor.cjs'));

// 1. Plain literal class inside assets/ftyshinidie.guard (NO wexguard_v8.so, NO wexshinidie.guard)
const plainDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/WexAiIkanBot;',
    methods: [
      {
        name: 'renamedMethod',
        plainStrings: [
          'https://ikanbot.marco.test',
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) MarcoWexTest/1.0'
        ]
      }
    ]
  }
]);
const plainGuardJar = wrapDexAsFtyGuardJar(plainDex);
const plainRes = wexMod.extractWex(plainGuardJar, 'wexikanbot-v1', '');
assert.equal(plainRes.adapter, 'wexikanbot-v1');
assert.equal(plainRes.defaultHost, 'https://ikanbot.marco.test');
assert.equal(plainRes.origin, 'https://ikanbot.marco.test');
assert.equal(plainRes.userAgent, 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) MarcoWexTest/1.0');

// 2. XOR-encrypted short[] table inside assets/ftyshinidie.guard (exercises resolveWexLiteralFallback 3b)
const xorPack = packShortTable(7, [
  { method: 'obf', value: 'https://ikanbot-xor.marco.test', mask: 0x3c },
  { method: 'obf', value: 'Mozilla/5.0 (iPad; CPU OS 18_0) MarcoWexXor/1.0', mask: 0x3d }
]);
const xorDex = buildSyntheticDex([
  {
    name: 'Lcom/github/catvod/spider/WexAiIkanBot;',
    shortValues: xorPack.values,
    methods: [{ name: 'obf', xorCalls: xorPack.placements }]
  }
]);
const xorGuardJar = wrapDexAsFtyGuardJar(xorDex);
const xorRes = wexMod.extractWex(xorGuardJar, 'wexikanbot-v1', '');
assert.equal(xorRes.defaultHost, 'https://ikanbot-xor.marco.test');
assert.equal(xorRes.origin, 'https://ikanbot-xor.marco.test');
assert.equal(xorRes.userAgent, 'Mozilla/5.0 (iPad; CPU OS 18_0) MarcoWexXor/1.0');

console.log(JSON.stringify({ ok: true, plainOrigin: plainRes.origin, xorOrigin: xorRes.origin }));
"""
        res = self._run_node(script)
        self.assertTrue(res["ok"])
        self.assertEqual(res["plainOrigin"], "https://ikanbot.marco.test")
        self.assertEqual(res["xorOrigin"], "https://ikanbot-xor.marco.test")

    def test_04_fy_adapter_redirects_and_catalogue_selectors(self) -> None:
        script = r"""
const fySrc = fs.readFileSync(path.join(catpawDir, 'drpy-fy-adapter.cjs'), 'utf8');
assert.ok(fySrc.startsWith('/* MARCO_IOS_CATPAW_PATCHED_V1 */'), 'Missing MARCO_IOS_CATPAW_PATCHED_V1 marker');
const fyRule = require(path.join(catpawDir, 'drpy-fy-adapter.cjs'));
const depsCode = fs.readFileSync(path.join(catpawDir, 'drpy-dependencies.js'), 'utf8');

const parserA = 'https://parser-a.marco.test/player/mplayer.php';
const parserB = 'https://parser-b.marco.test/player/mplayer.php';
const baseConfig = {
  origin: 'http://fy.marco.test',
  userAgent: 'Mozilla/5.0 MarcoFyTest/1.0',
  parsers: [parserA, parserB],
  parserMap: {
    co: parserA, BBA: parserA, vwnet: parserA, YYNB: parserA, JD4K: parserB,
    JD2K: parserB, qiyi: parserA, bilibili: parserA, qq: parserA, youku: parserA
  }
};
const ruleCode = fyRule(baseConfig);

function mountFySandbox(reqHandler) {
  const store = new Map();
  const sandbox = {
    console,
    Date,
    Math,
    JSON,
    Object,
    Array,
    String,
    Number,
    RegExp,
    Error,
    encodeURIComponent,
    decodeURIComponent,
    __drpy: {},
    local: {
      get: (ns, k) => store.get(ns + ':' + k),
      set: (ns, k, v) => store.set(ns + ':' + k, v),
      delete: (ns, k) => store.delete(ns + ':' + k)
    },
    joinUrl: (base, rel) => new URL(rel, base).href,
    unsupportedFeature: code => {
      sandbox.__drpyUnsupported = code;
      throw new Error(code);
    },
    req: reqHandler
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(depsCode, sandbox);
  vm.runInNewContext(ruleCode, sandbox);
  sandbox.rule._install();
  return sandbox;
}

// 1. Multi-hop redirect chain: http://fy.marco.test/ -> https://fy.marco.test/ -> https://www.fy.marco.test/
const hopLog = [];
const moduleItemHtml = `
<html><body>
  <div class="module-item">
    <a href="/voddetail/12345.html" title="星际迷航">
      <img data-original="https://cdn.marco.test/p12345.jpg" alt="星际迷航" />
    </a>
    <span class="module-item-note">HD中字</span>
  </div>
</body></html>`;

const sbRedirect = mountFySandbox((targetUrl) => {
  hopLog.push(targetUrl);
  if (targetUrl === 'http://fy.marco.test/') {
    return { code: 301, headers: { Location: 'https://fy.marco.test/' }, content: '' };
  }
  if (targetUrl === 'https://fy.marco.test/') {
    return { code: 302, headers: { Location: 'https://www.fy.marco.test/' }, content: '' };
  }
  if (targetUrl === 'https://www.fy.marco.test/') {
    return { code: 200, headers: {}, content: moduleItemHtml };
  }
  return { code: 404, headers: {}, content: '' };
});

const homeVod = sbRedirect.__drpy.homeVod();
assert.deepEqual(hopLog, [
  'http://fy.marco.test/',
  'https://fy.marco.test/',
  'https://www.fy.marco.test/'
]);
assert.equal(homeVod.list.length, 1);
assert.equal(homeVod.list[0].vod_id, '12345');
assert.equal(homeVod.list[0].vod_name, '星际迷航');
assert.equal(homeVod.list[0].vod_pic, 'https://cdn.marco.test/p12345.jpg');
assert.equal(homeVod.list[0].vod_remarks, 'HD中字');

// 2. 3-hop chain succeeds, 4th hop fails, cross-domain fails, HTTPS->HTTP downgrade fails
const hop3Log = [];
const sb3Hops = mountFySandbox((targetUrl) => {
  hop3Log.push(targetUrl);
  if (targetUrl === 'http://fy.marco.test/') return { code: 301, headers: { Location: 'https://fy.marco.test/' }, content: '' };
  if (targetUrl === 'https://fy.marco.test/') return { code: 302, headers: { Location: 'https://www.fy.marco.test/' }, content: '' };
  if (targetUrl === 'https://www.fy.marco.test/') return { code: 307, headers: { Location: 'https://www.fy.marco.test/index.html' }, content: '' };
  return { code: 200, headers: {}, content: moduleItemHtml };
});
assert.equal(sb3Hops.__drpy.homeVod().list.length, 1);
assert.equal(hop3Log.length, 4); // initial + 3 redirect hops

const sb4Hops = mountFySandbox((targetUrl) => {
  if (targetUrl === 'http://fy.marco.test/') return { code: 301, headers: { Location: 'https://fy.marco.test/' }, content: '' };
  if (targetUrl === 'https://fy.marco.test/') return { code: 302, headers: { Location: 'https://www.fy.marco.test/' }, content: '' };
  if (targetUrl === 'https://www.fy.marco.test/') return { code: 302, headers: { Location: 'https://www.fy.marco.test/h3' }, content: '' };
  return { code: 302, headers: { Location: 'https://www.fy.marco.test/h4' }, content: '' };
});
assert.throws(() => sb4Hops.__drpy.homeVod(), /drpy_source_unavailable/);

const sbCrossDomain = mountFySandbox(() => ({
  code: 302,
  headers: { Location: 'https://other-host.invalid/' },
  content: ''
}));
assert.throws(() => sbCrossDomain.__drpy.homeVod(), /drpy_source_unavailable/);

const sbDowngrade = mountFySandbox((targetUrl) => {
  if (targetUrl === 'http://fy.marco.test/') return { code: 301, headers: { Location: 'https://fy.marco.test/' }, content: '' };
  return { code: 302, headers: { Location: 'http://www.fy.marco.test/' }, content: '' };
});
assert.throws(() => sbDowngrade.__drpy.homeVod(), /drpy_source_unavailable/);

// 3. Verify catalogue() across .module-card-item, .vodlist_item, and bare a[href*="/voddetail/12345.html"] with data-original
const cases = [
  {
    name: 'module-card-item',
    html: '<div class="module-card-item"><a href="/voddetail/23456.html"><img data-original="https://cdn.marco.test/p23456.jpg" alt="沙丘纪元"/></a><span class="module-item-note">4K</span></div>',
    expectedId: '23456',
    expectedTitle: '沙丘纪元',
    expectedPic: 'https://cdn.marco.test/p23456.jpg',
    expectedRemark: '4K'
  },
  {
    name: 'vodlist_item',
    html: '<li class="vodlist_item"><a href="/voddetail/34567.html" title="深海回响"><img data-original="https://cdn.marco.test/p34567.jpg"/></a><span class="pic-text">更新至12集</span></li>',
    expectedId: '34567',
    expectedTitle: '深海回响',
    expectedPic: 'https://cdn.marco.test/p34567.jpg',
    expectedRemark: '更新至12集'
  },
  {
    name: 'bare-voddetail-anchor',
    html: '<section><a href="/voddetail/12345.html" title="裸链剧集"><img data-original="https://cdn.marco.test/bare12345.jpg"/></a></section>',
    expectedId: '12345',
    expectedTitle: '裸链剧集',
    expectedPic: 'https://cdn.marco.test/bare12345.jpg',
    expectedRemark: ''
  }
];

for (const tc of cases) {
  const sb = mountFySandbox(() => ({ code: 200, headers: {}, content: tc.html }));
  const parsed = sb.__drpy.homeVod().list;
  assert.equal(parsed.length, 1, `Expected 1 item for ${tc.name}`);
  assert.equal(parsed[0].vod_id, tc.expectedId, `vod_id mismatch for ${tc.name}`);
  assert.equal(parsed[0].vod_name, tc.expectedTitle, `vod_name mismatch for ${tc.name}`);
  assert.equal(parsed[0].vod_pic, tc.expectedPic, `vod_pic mismatch for ${tc.name}`);
  assert.equal(parsed[0].vod_remarks, tc.expectedRemark, `vod_remarks mismatch for ${tc.name}`);
}

console.log(JSON.stringify({ ok: true, redirectHopsVerified: hopLog.length, selectorCasesVerified: cases.length + 1 }));
"""
        res = self._run_node(script)
        self.assertTrue(res["ok"])
        self.assertEqual(res["redirectHopsVerified"], 3)
        self.assertEqual(res["selectorCasesVerified"], 4)

    def test_06_v11_host_reset_network_pool_patch(self) -> None:
        host_js = CATPAW_DIR / "host.cjs"
        self.assertTrue(host_js.is_file(), f"Missing patched host.cjs at {host_js}")
        text = host_js.read_text(encoding="utf-8")
        for token in (
            "MARCO_IOS_CATPAW_PATCHED_V1",
            "route === '_reset_network'",
            "destroyMainThreadNetworkPools",
            "__iosDestroyWorkerNetworkPools",
            "marco_reset_network",
            "undici.globalDispatcher.1",
        ):
            self.assertIn(token, text, f"host.cjs missing V11 token: {token}")
        proc = subprocess.run(
            ["node", "--check", str(host_js)],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, f"node --check failed on patched host.cjs: {proc.stderr}")


if __name__ == "__main__":
    unittest.main()
