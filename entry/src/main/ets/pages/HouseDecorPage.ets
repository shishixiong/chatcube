/**
 * 梦想小屋：全屋 3D 装修（ArkGraphics 3D 原生版）。
 *
 * 第一版只做 2 张餐桌 + 2 把餐椅，但场景是完整的全屋 house.glb：
 *   - 右侧点选家具 → 3D 视图里点地面（Camera.raycast 命中地板）放下；
 *   - 点已放家具选中，再点地面移动；底部按钮旋转 / 删除；
 *   - 布局写入 Preferences，下次进入自动恢复；
 *   - 强制横屏，退出页面恢复原方向。
 *
 * 入口：NavPathStack.pushPath({ name: 'HouseDecorPage' })。
 * 这个页面故意先不做首页入口，方便先把摆放机制调稳再接主屏。
 */

import { router, window } from '@kit.ArkUI'
import {
  Camera,
  EnvironmentBackgroundType,
  LightType,
  Node,
  Position3,
  Quaternion,
  Scene,
  SceneResourceFactory,
  Vec2
} from '@kit.ArkGraphics3D'
import { getPreferencesService, PreferenceKeys } from '../services/PreferencesService'
import { getAppUiState } from '../state/AppUiState'

interface DecorFurnitureDef {
  id: string
  name: string
  sizeLabel: string
  modelPath: string
  thumbPath: string
}

interface DecorPlacedItem {
  id: string
  assetId: string
  node: Node
  x: number
  y: number
  z: number
  rotationY: number
}

interface DecorSavedItem {
  assetId: string
  x: number
  y: number
  z: number
  rotationY: number
}

const DECOR_CATALOG: DecorFurnitureDef[] = [
  {
    id: 'table_rect',
    name: '原木长餐桌',
    sizeLabel: '1400×800×750mm',
    modelPath: 'house3d/furniture/table_rect.glb',
    thumbPath: 'house3d/thumbs/table_rect.png'
  },
  {
    id: 'table_round',
    name: '圆餐桌',
    sizeLabel: 'Ø1100×750mm',
    modelPath: 'house3d/furniture/table_round.glb',
    thumbPath: 'house3d/thumbs/table_round.png'
  },
  {
    id: 'chair_wood',
    name: '原木餐椅',
    sizeLabel: '450×460×860mm',
    modelPath: 'house3d/furniture/chair_wood.glb',
    thumbPath: 'house3d/thumbs/chair_wood.png'
  },
  {
    id: 'chair_soft',
    name: '软包餐椅',
    sizeLabel: '490×500×885mm',
    modelPath: 'house3d/furniture/chair_soft.glb',
    thumbPath: 'house3d/thumbs/chair_soft.png'
  }
]

const HOUSE_CENTER_X: number = 6.275
const HOUSE_CENTER_Z: number = -4.5
const HOUSE_HALF_WIDTH: number = 6.275
const HOUSE_HALF_DEPTH: number = 4.5
const DECOR_FOV_Y: number = 50 * Math.PI / 180
const DECOR_FIT_MARGIN: number = 0.85
const DECOR_LAYOUT_KEY: string = PreferenceKeys.HOUSE_DECOR_LAYOUT_JSON

let houseDecorPagePathStack: NavPathStack | null = null

@Entry
@ComponentV2
struct HouseDecorPage {
  @Local sceneOpt: SceneOptions | null = null
  @Local errorMessage: string = ''
  @Local armedAssetId: string = ''
  @Local selectedItemId: string = ''
  @Local selectedItemName: string = ''
  @Local placedCount: number = 0

  private scene: Scene | null = null
  private camera: Camera | null = null
  private floorNode: Node | null = null
  private templates: Map<string, Scene> = new Map()
  private placed: DecorPlacedItem[] = []
  private nextItemUid: number = 1
  private viewWidth: number = 0
  private viewHeight: number = 0
  private pageWindow: window.Window | null = null
  private savedOrientation: window.Orientation = window.Orientation.UNSPECIFIED
  private busy: boolean = false
  private disposed: boolean = false

  private get topAvoidVp(): number {
    return this.px2vp(getAppUiState().topAvoidHeight)
  }

  private get bottomAvoidVp(): number {
    return this.px2vp(getAppUiState().bottomAvoidHeight)
  }

  private px2vp(px: number): number {
    return px / (this.getUIContext().getHostContext()?.resourceManager.getDeviceCapabilitySync().screenDensity ?? 3) * 160
  }

  aboutToAppear(): void {
    this.disposed = false
    this.applyLandscape()
    this.initScene()
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.restoreOrientation()
    this.disposeScene()
  }

  private async applyLandscape(): Promise<void> {
    try {
      const win = await window.getLastWindow(getContext(this))
      this.pageWindow = win
      this.savedOrientation = win.getPreferredOrientation()
      await win.setPreferredOrientation(window.Orientation.LANDSCAPE)
    } catch (error) {
      console.warn('HouseDecorPage', `setPreferredOrientation failed: ${JSON.stringify(error)}`)
    }
  }

  private restoreOrientation(): void {
    if (this.pageWindow === null) {
      return
    }
    try {
      this.pageWindow.setPreferredOrientation(this.savedOrientation)
    } catch (error) {
      console.warn('HouseDecorPage', `restore orientation failed: ${JSON.stringify(error)}`)
    }
  }

  private handleBack(): void {
    if (houseDecorPagePathStack !== null && houseDecorPagePathStack.size() > 0) {
      houseDecorPagePathStack.pop()
      return
    }
    router.back()
  }

  private async initScene(): Promise<void> {
    this.errorMessage = ''
    try {
      await getPreferencesService().initialize(getContext(this))
    } catch (error) {
      // 读不到偏好设置时仍然让场景加载；布局暂时不能保存/恢复。
      console.warn('HouseDecorPage', `preferences init failed: ${JSON.stringify(error)}`)
    }
    try {
      const loadedScene = await Scene.load($rawfile('house3d/house.glb'))
      if (this.disposed) {
        loadedScene.destroy()
        return
      }
      this.scene = loadedScene
      const factory: SceneResourceFactory = loadedScene.getResourceFactory()
      const rootNode: Node | null = loadedScene.root

      // 全屋底模自带一张餐桌；装修游戏里要从空屋开始，先把它藏起来。
      const staticTable: Node | null = this.findNodeByName(rootNode, 'dining_table')
      if (staticTable !== null) {
        staticTable.visible = false
      }
      this.floorNode = this.findNodeByName(rootNode, 'house_floors')
      if (this.floorNode === null) {
        throw new Error('house_floors node not found')
      }

      this.camera = await factory.createCamera({ name: 'DecorCamera' })
      this.camera.enabled = true
      this.camera.fov = DECOR_FOV_Y
      this.camera.nearPlane = 0.1
      this.camera.farPlane = 120
      this.camera.clearColor = { r: 0.965, g: 0.945, b: 0.9, a: 1.0 }
      this.camera.position = { x: HOUSE_CENTER_X, y: 12.5, z: HOUSE_CENTER_Z }
      this.camera.rotation = { x: -Math.SQRT1_2, y: 0, z: 0, w: Math.SQRT1_2 }
      loadedScene.environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE

      await this.createLights(factory)
      await this.loadFurnitureTemplates()
      if (this.disposed) {
        return
      }
      await this.restoreLayout()
      if (this.disposed) {
        return
      }
      this.updateCameraFit()
      this.sceneOpt = { scene: loadedScene, modelType: ModelType.SURFACE } as SceneOptions
    } catch (error) {
      console.error('HouseDecorPage', `initScene failed: ${JSON.stringify(error)}`)
      this.errorMessage = '3D 场景加载失败，请返回重试'
    }
  }

  private async createLights(factory: SceneResourceFactory): Promise<void> {
    const keyLight = await factory.createLight({ name: 'DecorKeyLight' }, LightType.DIRECTIONAL)
    keyLight.enabled = true
    keyLight.color = { r: 1.0, g: 0.97, b: 0.92, a: 1.0 }
    keyLight.intensity = 1.8
    keyLight.shadowEnabled = true
    // 向下偏北的平行光
    keyLight.rotation = { x: -0.5, y: 0, z: 0, w: 0.8660254 }

    const fillLight = await factory.createLight({ name: 'DecorFillLight' }, LightType.DIRECTIONAL)
    fillLight.enabled = true
    fillLight.color = { r: 0.92, g: 0.95, b: 1.0, a: 1.0 }
    fillLight.intensity = 0.65
    fillLight.shadowEnabled = false
    // 向下偏南的补光
    fillLight.rotation = { x: 0, y: 0.8660254, z: 0.5, w: 0 }
  }

  private async loadFurnitureTemplates(): Promise<void> {
    for (let i = 0; i < DECOR_CATALOG.length; i++) {
      const item: DecorFurnitureDef = DECOR_CATALOG[i]
      const template: Scene = await Scene.load($rawfile(item.modelPath))
      if (this.disposed) {
        template.destroy()
        return
      }
      this.templates.set(item.id, template)
    }
  }

  private async restoreLayout(): Promise<void> {
    const raw: string = await getPreferencesService().getString(DECOR_LAYOUT_KEY, '')
    if (raw.length === 0) {
      return
    }
    let savedItems: DecorSavedItem[] = []
    try {
      savedItems = JSON.parse(raw) as DecorSavedItem[]
    } catch (error) {
      console.warn('HouseDecorPage', `parse saved layout failed: ${JSON.stringify(error)}`)
      return
    }
    for (let i = 0; i < savedItems.length; i++) {
      const saved: DecorSavedItem = savedItems[i]
      const template: Scene | undefined = this.templates.get(saved.assetId)
      if (template === undefined || this.scene === null) {
        continue
      }
      const uid: string = this.nextItemId()
      const node: Node = this.scene.importScene(uid, template, null)
      node.position = { x: saved.x, y: saved.y, z: saved.z }
      node.rotation = this.yawQuaternion(saved.rotationY)
      const record: DecorPlacedItem = {
        id: uid,
        assetId: saved.assetId,
        node: node,
        x: saved.x,
        y: saved.y,
        z: saved.z,
        rotationY: saved.rotationY
      }
      this.placed.push(record)
    }
    this.placedCount = this.placed.length
  }

  private disposeScene(): void {
    this.sceneOpt = null
    if (this.scene !== null) {
      this.scene.destroy()
      this.scene = null
    }
    this.templates.forEach((template: Scene) => {
      template.destroy()
    })
    this.templates.clear()
    this.placed = []
    this.placedCount = 0
    this.camera = null
    this.floorNode = null
    this.armedAssetId = ''
    this.selectedItemId = ''
    this.selectedItemName = ''
  }

  private findNodeByName(node: Node | null, name: string): Node | null {
    if (node === null) {
      return null
    }
    if (node.name === name) {
      return node
    }
    const count: number = node.children.count()
    for (let i = 0; i < count; i++) {
      const child: Node | null = node.children.get(i)
      if (child !== null) {
        const found: Node | null = this.findNodeByName(child, name)
        if (found !== null) {
          return found
        }
      }
    }
    return null
  }

  private updateCameraFit(): void {
    if (this.camera === null || this.viewWidth <= 0 || this.viewHeight <= 0) {
      return
    }
    const aspect: number = this.viewWidth / this.viewHeight
    const tanHalf: number = Math.tan(DECOR_FOV_Y / 2)
    const fitForDepth: number = (HOUSE_HALF_DEPTH + DECOR_FIT_MARGIN) / tanHalf
    const fitForWidth: number = (HOUSE_HALF_WIDTH + DECOR_FIT_MARGIN) / (tanHalf * aspect)
    const cameraHeight: number = Math.max(fitForDepth, fitForWidth)
    this.camera.fov = DECOR_FOV_Y
    this.camera.position = { x: HOUSE_CENTER_X, y: cameraHeight, z: HOUSE_CENTER_Z }
    // 相机朝下，画面顶部朝北（-Z）。
    this.camera.rotation = { x: -Math.SQRT1_2, y: 0, z: 0, w: Math.SQRT1_2 }
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type !== TouchType.Up || this.viewWidth <= 0 || this.viewHeight <= 0) {
      return
    }
    let touch: TouchObject | null = null
    if (event.changedTouches.length > 0) {
      touch = event.changedTouches[0]
    } else if (event.touches.length > 0) {
      touch = event.touches[0]
    }
    if (touch === null) {
      return
    }
    const nx: number = Math.min(0.999, Math.max(0.001, touch.x / this.viewWidth))
    const ny: number = Math.min(0.999, Math.max(0.001, touch.y / this.viewHeight))
    this.handleTap(nx, ny)
  }

  private async handleTap(nx: number, ny: number): Promise<void> {
    if (this.busy || this.camera === null || this.scene === null) {
      return
    }
    this.busy = true
    try {
      const viewPos: Vec2 = { x: nx, y: ny }
      if (this.armedAssetId.length > 0) {
        const floorPoint: Position3 | null = await this.raycastFloor(viewPos)
        if (floorPoint !== null) {
          await this.placeItem(this.armedAssetId, floorPoint.x, floorPoint.y, floorPoint.z)
        }
        return
      }

      const hitItem: Node | null = await this.pickFurniture(viewPos)
      if (hitItem !== null) {
        this.toggleSelected(hitItem)
        return
      }

      if (this.selectedItemId.length > 0) {
        const floorPoint: Position3 | null = await this.raycastFloor(viewPos)
        if (floorPoint !== null) {
          this.moveSelected(floorPoint)
        }
      }
    } catch (error) {
      console.error('HouseDecorPage', `tap failed: ${JSON.stringify(error)}`)
    } finally {
      this.busy = false
    }
  }

  private async raycastFloor(viewPos: Vec2): Promise<Position3 | null> {
    if (this.camera === null || this.floorNode === null) {
      return null
    }
    const hits = await this.camera.raycast(viewPos, { rootNode: this.floorNode })
    if (hits.length === 0) {
      return null
    }
    const point: Position3 = hits[0].hitPosition
    if (point.y < -0.2) {
      return null
    }
    return { x: point.x, y: point.y, z: point.z }
  }

  private async pickFurniture(viewPos: Vec2): Promise<Node | null> {
    if (this.camera === null) {
      return null
    }
    const hits = await this.camera.raycast(viewPos, {})
    for (let i = 0; i < hits.length; i++) {
      const itemRoot: Node | null = this.findItemRoot(hits[i].node)
      if (itemRoot !== null) {
        return itemRoot
      }
    }
    return null
  }

  private findItemRoot(node: Node | null): Node | null {
    let current: Node | null = node
    while (current !== null) {
      if (current.name.startsWith('item_')) {
        return current
      }
      current = current.parent
    }
    return null
  }

  private findPlaced(id: string): DecorPlacedItem | null {
    for (let i = 0; i < this.placed.length; i++) {
      if (this.placed[i].id === id) {
        return this.placed[i]
      }
    }
    return null
  }

  private catalogItem(id: string): DecorFurnitureDef | null {
    for (let i = 0; i < DECOR_CATALOG.length; i++) {
      if (DECOR_CATALOG[i].id === id) {
        return DECOR_CATALOG[i]
      }
    }
    return null
  }

  private nextItemId(): string {
    const id: string = 'item_' + this.nextItemUid
    this.nextItemUid += 1
    return id
  }

  private yawQuaternion(angle: number): Quaternion {
    return { x: 0, y: Math.sin(angle / 2), z: 0, w: Math.cos(angle / 2) }
  }

  private async placeItem(assetId: string, x: number, y: number, z: number): Promise<void> {
    if (this.scene === null) {
      return
    }
    const template: Scene | undefined = this.templates.get(assetId)
    if (template === undefined) {
      return
    }
    const uid: string = this.nextItemId()
    const node: Node = this.scene.importScene(uid, template, null)
    node.position = { x: x, y: y, z: z }
    node.rotation = this.yawQuaternion(0)
    const record: DecorPlacedItem = {
      id: uid,
      assetId: assetId,
      node: node,
      x: x,
      y: y,
      z: z,
      rotationY: 0
    }
    this.placed.push(record)
    this.placedCount = this.placed.length
    await this.saveLayout()
  }

  private toggleSelected(itemRoot: Node): void {
    if (this.selectedItemId === itemRoot.name) {
      this.selectedItemId = ''
      this.selectedItemName = ''
      return
    }
    const record: DecorPlacedItem | null = this.findPlaced(itemRoot.name)
    if (record === null) {
      return
    }
    const def: DecorFurnitureDef | null = this.catalogItem(record.assetId)
    this.selectedItemId = itemRoot.name
    this.selectedItemName = def === null ? '家具' : def.name
  }

  private moveSelected(point: Position3): void {
    const record: DecorPlacedItem | null = this.findPlaced(this.selectedItemId)
    if (record === null) {
      return
    }
    record.node.position = { x: point.x, y: point.y, z: point.z }
    record.x = point.x
    record.y = point.y
    record.z = point.z
    this.saveLayout()
  }

  private rotateSelected(deltaDegrees: number): void {
    const record: DecorPlacedItem | null = this.findPlaced(this.selectedItemId)
    if (record === null) {
      return
    }
    const twoPi: number = Math.PI * 2
    let nextAngle: number = (record.rotationY + deltaDegrees * Math.PI / 180) % twoPi
    if (nextAngle < 0) {
      nextAngle += twoPi
    }
    record.rotationY = nextAngle
    record.node.rotation = this.yawQuaternion(nextAngle)
    this.saveLayout()
  }

  private deleteSelected(): void {
    const index: number = this.findPlacedIndex(this.selectedItemId)
    if (index < 0) {
      return
    }
    const record: DecorPlacedItem = this.placed[index]
    const parent: Node | null = record.node.parent
    if (parent !== null) {
      parent.children.remove(record.node)
    }
    this.placed.splice(index, 1)
    this.placedCount = this.placed.length
    this.selectedItemId = ''
    this.selectedItemName = ''
    this.saveLayout()
  }

  private findPlacedIndex(id: string): number {
    for (let i = 0; i < this.placed.length; i++) {
      if (this.placed[i].id === id) {
        return i
      }
    }
    return -1
  }

  private clearAll(): void {
    for (let i = 0; i < this.placed.length; i++) {
      const parent: Node | null = this.placed[i].node.parent
      if (parent !== null) {
        parent.children.remove(this.placed[i].node)
      }
    }
    this.placed = []
    this.placedCount = 0
    this.armedAssetId = ''
    this.selectedItemId = ''
    this.selectedItemName = ''
    this.saveLayout()
  }

  private confirmClearAll(): void {
    if (this.placedCount === 0) {
      return
    }
    AlertDialog.show({
      title: '清空家具',
      message: '会清空已经摆好的所有家具，确定吗？',
      primaryButton: {
        value: '取消',
        action: (): void => {}
      },
      secondaryButton: {
        value: '清空',
        action: (): void => {
          this.clearAll()
        }
      }
    })
  }

  private async saveLayout(): Promise<void> {
    const data: DecorSavedItem[] = []
    for (let i = 0; i < this.placed.length; i++) {
      const record: DecorPlacedItem = this.placed[i]
      const saved: DecorSavedItem = {
        assetId: record.assetId,
        x: record.x,
        y: record.y,
        z: record.z,
        rotationY: record.rotationY
      }
      data.push(saved)
    }
    try {
      await getPreferencesService().setString(DECOR_LAYOUT_KEY, JSON.stringify(data))
    } catch (error) {
      console.error('HouseDecorPage', `saveLayout failed: ${JSON.stringify(error)}`)
    }
  }

  private toggleArm(assetId: string): void {
    if (this.armedAssetId === assetId) {
      this.armedAssetId = ''
      return
    }
    this.armedAssetId = assetId
    this.selectedItemId = ''
    this.selectedItemName = ''
  }

  private endPlacement(): void {
    this.armedAssetId = ''
  }

  private clearSelection(): void {
    this.selectedItemId = ''
    this.selectedItemName = ''
  }

  private armedName(): string {
    const def: DecorFurnitureDef | null = this.catalogItem(this.armedAssetId)
    return def === null ? '家具' : def.name
  }

  @Builder
  private FurnitureCard(item: DecorFurnitureDef) {
    Column({ space: 2 }) {
      Image($rawfile(item.thumbPath))
        .width(62)
        .height(62)
        .objectFit(ImageFit.Contain)
      Text(item.name)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#4B3523')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(item.sizeLabel)
        .fontSize(8.5)
        .fontColor('#9B7D61')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(100)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.armedAssetId === item.id ? '#F9E2C8' : '#F7EDDF')
    .borderRadius(12)
    .border({
      width: this.armedAssetId === item.id ? 2 : 1,
      color: this.armedAssetId === item.id ? '#B96A37' : '#E9DAC8'
    })
    .onClick((): void => {
      this.toggleArm(item.id)
    })
  }

  @Builder
  private CatalogPanel() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(12)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#5A3D26')
          .backgroundColor('#F0E1CF')
          .onClick((): void => {
            this.handleBack()
          })
        Column({ space: 1 }) {
          Text('梦想小屋')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#3E2B1D')
          Text('全屋装修 · 已放 ' + this.placedCount + ' 件')
            .fontSize(10)
            .fontColor('#9B7D61')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 8 })
        Button('清空')
          .fontSize(12)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#8B5A39')
          .backgroundColor('#F5E9DB')
          .onClick((): void => {
            this.confirmClearAll()
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('选一件家具，再点地面放下')
        .width('100%')
        .fontSize(11)
        .fontColor('#8B6F55')
        .margin({ top: 6, bottom: 8 })

      Scroll() {
        Column({ space: 10 }) {
          Grid() {
            ForEach(DECOR_CATALOG, (item: DecorFurnitureDef) => {
              GridItem() {
                this.FurnitureCard(item)
              }
            }, (item: DecorFurnitureDef) => item.id)
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .width('100%')
          .height(208)

          Text('点已放家具可选中，再点地面移动。\n底部按钮可以旋转或删除。')
            .width('100%')
            .fontSize(10.5)
            .fontColor('#9B7D61')
            .lineHeight(16)
            .padding({ bottom: 4 })
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
    }
    .width(236)
    .height('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
    .backgroundColor('#FFF9F0')
    .border({ width: { left: 1 }, color: '#E8D9C6' })
  }

  @Builder
  private BottomActionBar() {
    Row({ space: 6 }) {
      if (this.armedAssetId.length > 0) {
        Text('正在摆放：' + this.armedName())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#5A3D26')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('结束摆放')
          .fontSize(12)
          .height(32)
          .padding({ left: 12, right: 12 })
          .fontColor('#FFF9F0')
          .backgroundColor('#B96A37')
          .onClick((): void => {
            this.endPlacement()
          })
      } else if (this.selectedItemId.length > 0) {
        Text('已选中：' + this.selectedItemName)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor('#5A3D26')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('左转')
          .fontSize(11)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#5A3D26')
          .backgroundColor('#F0E1CF')
          .onClick((): void => {
            this.rotateSelected(-15)
          })
        Button('右转')
          .fontSize(11)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#5A3D26')
          .backgroundColor('#F0E1CF')
          .onClick((): void => {
            this.rotateSelected(15)
          })
        Button('删除')
          .fontSize(11)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#9C3B2E')
          .backgroundColor('#F8E2DA')
          .onClick((): void => {
            this.deleteSelected()
          })
        Button('取消')
          .fontSize(11)
          .height(30)
          .padding({ left: 8, right: 8 })
          .fontColor('#6F5B48')
          .backgroundColor('#F2E8DB')
          .onClick((): void => {
            this.clearSelection()
          })
      } else {
        Text('选右侧家具，再点地面摆放')
          .fontSize(12)
          .fontColor('#8B6F55')
          .layoutWeight(1)
      }
    }
    .width('100%')
    .height(58)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#FFF9F0')
    .border({ width: { top: 1 }, color: '#E8D9C6' })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private Viewport() {
    Stack() {
      if (this.sceneOpt !== null) {
        Component3D(this.sceneOpt)
          .width('100%')
          .height('100%')
          .onTouch((event: TouchEvent): void => {
            this.handleTouch(event)
          })
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            this.viewWidth = newArea.width as number
            this.viewHeight = newArea.height as number
            this.updateCameraFit()
          })
      } else if (this.errorMessage.length > 0) {
        Column({ space: 8 }) {
          Text('小屋暂时没有加载出来')
            .fontSize(16)
            .fontColor('#5A3D26')
          Text(this.errorMessage)
            .fontSize(12)
            .fontColor('#9B7D61')
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .height('100%')
      } else {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(34)
            .height(34)
            .color('#B96A37')
          Text('正在布置小屋…')
            .fontSize(13)
            .fontColor('#8B6F55')
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4EBDD')
  }

  build() {
    Row() {
      Column() {
        this.Viewport()
        this.BottomActionBar()
      }
      .layoutWeight(1)
      .height('100%')

      this.CatalogPanel()
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topAvoidVp, bottom: this.bottomAvoidVp })
    .backgroundColor('#F4EBDD')
  }
}

@Builder
export function HouseDecorPageBuilder(name: string, param: Object) {
  NavDestination() {
    HouseDecorPage()
  }
  .hideTitleBar(true)
  .hideBackButton(true)
  .onReady((context: NavDestinationContext) => {
    houseDecorPagePathStack = context.pathStack
  })
  .onBackPressed((): boolean => {
    if (houseDecorPagePathStack !== null && houseDecorPagePathStack.size() > 0) {
      houseDecorPagePathStack.pop()
    }
    return true
  })
}
