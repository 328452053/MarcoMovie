// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only
// Standalone ArkUI preview host. The production component handles each tap
// and long press. This host logs its callbacks and supplies the next selection.
import { OhosNativeDock } from '../plugins/OhosNativeDock';
import { OhosNativeDockState } from '../plugins/OhosNativeDockModel';
import { supportsInteractiveMaterials } from '../plugins/OhosImmersiveMaterial';

function stateFor(selected: number, width: number, material: boolean): OhosNativeDockState {
  const model: OhosNativeDockState = new OhosNativeDockState();
  model.selected = selected;
  model.labels = ['首页', '直播', '片库', '设置'];
  model.dockWidth = width >= 600 ? 332 : 284;
  model.dockHeight = 56;
  model.dark = true;
  model.interactiveMaterials = material;
  return model;
}

@Entry
@Component
struct Index {
  @State private model: OhosNativeDockState = stateFor(0, 390, false);
  private viewportWidth: number = 390;
  private material: boolean = false;

  aboutToAppear(): void {
    try {
      this.material = supportsInteractiveMaterials();
    } catch (err) {
      console.warn('MARCO_DOCK_MATERIAL unavailable ' + String(err));
    }
    console.info('MARCO_DOCK_MATERIAL ' + this.material);
    this.model = stateFor(this.model.selected, this.viewportWidth, this.material);
  }

  private activate(index: number, kind: string): void {
    console.info('MARCO_DOCK_ACTION ' + kind + ' ' + index);
    if (kind === 'select') {
      this.model = stateFor(index, this.viewportWidth, this.material);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Image($rawfile('film-a-backdrop.png'))
        .width('100%').height('100%').objectFit(ImageFit.Cover)
      Image($rawfile('film-a-clearlogo.png'))
        .objectFit(ImageFit.Contain).width('44%').height(58).margin({ bottom: 88 })
      Row() {
        OhosNativeDock({
          model: this.model,
          onAction: (index: number, kind: string): void => this.activate(index, kind),
        })
      }
      .id('marco-preview-selection-' + this.model.selected.toString())
      .width(this.model.dockWidth).height(this.model.dockHeight).margin({ bottom: 8 })
    }
    .width('100%').height('100%')
    .onAreaChange((_old: Area, current: Area): void => {
      const width: number = parseFloat(current.width.toString());
      if (width > 0 && width !== this.viewportWidth) {
        this.viewportWidth = width;
        this.model = stateFor(this.model.selected, width, this.material);
      }
    })
  }
}
