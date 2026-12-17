/**
 * 梦想小屋：全屋 3D 装修（ArkGraphics 3D 原生版）。
 *
 * 第一版只做 2 张餐桌 + 2 把餐椅，但场景是完整的全屋 house.glb：
 *   - 右侧点选家具 → 3D 视图里点地面（Camera.raycast 命中地板）放下；
 *   - 也可以把右侧家具卡片直接拖到 3D 视图里松手放下；
 *   - 点已放家具选中，再点地面移动或按住拖动；底部按钮旋转 / 删除；
 *   - 左上「视角」进入观察模式：单指旋转、双指缩放/平移、点地面换中心、室内视角；
 *   - 布局写入 Preferences，下次进入自动恢复；
 *   - 强制横屏，退出页面恢复原方向。
 *
 * 入口：儿童主屏「动手玩 · 梦想小屋」卡片；Index 用全屏 content cover 打开
 * HouseDecorGame，避开分栏/底部 Tab。路由 HouseDecorPage 仅保留用于预览。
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
  Vec2,
  Vec3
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


// ---------------------------------------------------------------------------
//  相机数学（参考 ArkGraphics 3D 官方 lookAt 示例）
// ---------------------------------------------------------------------------

function decorVecSub(l: Vec3, r: Vec3): Vec3 {
  return { x: l.x - r.x, y: l.y - r.y, z: l.z - r.z }
}

function decorVecDot(l: Vec3, r: Vec3): number {
  return l.x * r.x + l.y * r.y + l.z * r.z
}

function decorVecCross(l: Vec3, r: Vec3): Vec3 {
  return {
    x: l.y * r.z - l.z * r.y,
    y: l.z * r.x - l.x * r.z,
    z: l.x * r.y - l.y * r.x
  }
}

function decorVecNormalize(l: Vec3): Vec3 {
  const d: number = Math.sqrt(decorVecDot(l, l))
  return { x: l.x / d, y: l.y / d, z: l.z / d }
}

function decorQuatMul(l: Quaternion, d: number): Quaternion {
  return { x: l.x * d, y: l.y * d, z: l.z * d, w: l.w * d }
}

function decorLookAt(node: Node, eye: Vec3, center: Vec3, up: Vec3): void {
  let t: number = 0
  let q: Quaternion = { x: 0, y: 0, z: 0, w: 0 }
  const f: Vec3 = decorVecNormalize(decorVecSub(center, eye))
  const m0: Vec3 = decorVecNormalize(decorVecCross(f, up))
  const m1: Vec3 = decorVecCross(m0, f)
  const m2: Vec3 = { x: -f.x, y: -f.y, z: -f.z }
  if (m2.z < 0) {
    if (m0.x > m1.y) {
      t = 1.0 + m0.x - m1.y - m2.z
      q = {
        x: t,
        y: m0.y + m1.x,
        z: m2.x + m0.z,
        w: m1.z - m2.y
      }
    } else {
      t = 1.0 - m0.x + m1.y - m2.z
      q = {
        x: m0.y + m1.x,
        y: t,
        z: m1.z + m2.y,
        w: m2.x - m0.z
      }
    }
  } else {
    if (m0.x < -m1.y) {
      t = 1.0 - m0.x - m1.y + m2.z
      q = {
        x: m2.x + m0.z,
        y: m1.z + m2.y,
        z: t,
        w: m0.y - m1.x
      }
    } else {
      t = 1.0 + m0.x + m1.y + m2.z
      q = {
        x: m1.z - m2.y,
        y: m2.x - m0.z,
        z: m0.y - m1.x,
        w: t
      }
    }
  }
  node.position = eye
  node.rotation = decorQuatMul(q, 0.5 / Math.sqrt(t))
}


let houseDecorPagePathStack: NavPathStack | null = null

@ComponentV2
export struct HouseDecorGame {
  @Event onClose: () => void = () => {}
  @Local sceneOpt: SceneOptions | null = null
  @Local errorMessage: string = ''
  @Local armedAssetId: string = ''
  @Local selectedItemId: string = ''
  @Local selectedItemName: string = ''
  @Local placedCount: number = 0
  @Local draggingAssetId: string = ''
  @Local dragAssetName: string = ''
  @Local dragThumbPath: string = ''
  @Local dragWindowX: number = 0
  @Local dragWindowY: number = 0
  @Local cameraMode: string = 'decor'
  @Local viewPreset: string = 'top'

  private scene: Scene | null = null
  private camera: Camera | null = null
  private floorNode: Node | null = null
  private templates: Map<string, Scene> = new Map()
  private placed: DecorPlacedItem[] = []
  private nextItemUid: number = 1
  private viewWidth: number = 0
  private viewHeight: number = 0
  private viewLeft: number = 0
  private viewTop: number = 0
  private rootLeft: number = 0
  private rootTop: number = 0
  private cardTouchAssetId: string = ''
  private cardTouchStartX: number = 0
  private cardTouchStartY: number = 0
  private cardTouchMoved: boolean = false
  private surfaceTouchDown: boolean = false
  private surfaceTouchStartX: number = 0
  private surfaceTouchStartY: number = 0
  private surfaceTouchMoved: boolean = false
  private dragMoveBusy: boolean = false
  private dragMovePending: boolean = false
  private dragMoveX: number = 0
  private dragMoveY: number = 0
  private orbitTarget: Position3 = { x: HOUSE_CENTER_X, y: 0, z: HOUSE_CENTER_Z }
  private orbitYaw: number = 0
  private orbitPitch: number = Math.PI / 2
  private orbitDistance: number = 12.5
  private insideEye: Position3 = { x: 3.1, y: 1.6, z: -5.1 }
  private insideYaw: number = 0
  private insidePitch: number = 0
  private insideFov: number = DECOR_FOV_Y
  private cameraTouchActive: boolean = false
  private cameraTapCandidate: boolean = false
  private cameraMoved: boolean = false
  private cameraFingerCount: number = 0
  private cameraLastX: number = 0
  private cameraLastY: number = 0
  private cameraLastDistance: number = 0
  private cameraLastMidX: number = 0
  private cameraLastMidY: number = 0
  private cameraStartX: number = 0
  private cameraStartY: number = 0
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
    this.onClose()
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
    this.resetDragPreview()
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

  private clamp(value: number, min: number, max: number): number {
    return Math.min(max, Math.max(min, value))
  }

  private computeTopFitDistance(): number {
    if (this.viewWidth <= 0 || this.viewHeight <= 0) {
      return 12.5
    }
    const aspect: number = this.viewWidth / this.viewHeight
    const tanHalf: number = Math.tan(DECOR_FOV_Y / 2)
    const fitForDepth: number = (HOUSE_HALF_DEPTH + DECOR_FIT_MARGIN) / tanHalf
    const fitForWidth: number = (HOUSE_HALF_WIDTH + DECOR_FIT_MARGIN) / (tanHalf * aspect)
    return Math.max(fitForDepth, fitForWidth)
  }

  private computeOrbitFitDistance(): number {
    if (this.viewWidth <= 0 || this.viewHeight <= 0) {
      return 18.5
    }
    const aspect: number = this.viewWidth / this.viewHeight
    const halfV: number = DECOR_FOV_Y / 2
    const halfH: number = Math.atan(Math.tan(halfV) * aspect)
    const half: number = Math.min(halfV, halfH)
    const radius: number = Math.sqrt(HOUSE_HALF_WIDTH * HOUSE_HALF_WIDTH +
      HOUSE_HALF_DEPTH * HOUSE_HALF_DEPTH + 1.5 * 1.5)
    return radius / Math.sin(half) * 1.08
  }

  private applyCamera(): void {
    if (this.camera === null) {
      return
    }
    if (this.viewPreset === 'inside') {
      this.applyInsideCamera()
      return
    }
    if (this.viewPreset === 'top') {
      this.camera.position = {
        x: this.orbitTarget.x,
        y: this.orbitTarget.y + this.orbitDistance,
        z: this.orbitTarget.z
      }
      // 相机朝下，画面顶部朝北（-Z）。
      this.camera.rotation = { x: -Math.SQRT1_2, y: 0, z: 0, w: Math.SQRT1_2 }
      this.camera.fov = DECOR_FOV_Y
      return
    }
    const cosPitch: number = Math.cos(this.orbitPitch)
    const eye: Position3 = {
      x: this.orbitTarget.x + this.orbitDistance * cosPitch * Math.sin(this.orbitYaw),
      y: this.orbitTarget.y + this.orbitDistance * Math.sin(this.orbitPitch),
      z: this.orbitTarget.z + this.orbitDistance * cosPitch * Math.cos(this.orbitYaw)
    }
    decorLookAt(this.camera, eye, this.orbitTarget, { x: 0, y: 1, z: 0 })
    this.camera.fov = DECOR_FOV_Y
  }

  private applyInsideCamera(): void {
    if (this.camera === null) {
      return
    }
    const cosPitch: number = Math.cos(this.insidePitch)
    const forward: Vec3 = {
      x: -Math.sin(this.insideYaw) * cosPitch,
      y: Math.sin(this.insidePitch),
      z: -Math.cos(this.insideYaw) * cosPitch
    }
    const target: Position3 = {
      x: this.insideEye.x + forward.x * 2.0,
      y: this.insideEye.y + forward.y * 2.0,
      z: this.insideEye.z + forward.z * 2.0
    }
    decorLookAt(this.camera, this.insideEye, target, { x: 0, y: 1, z: 0 })
    this.camera.fov = this.insideFov
  }

  private updateCameraFit(): void {
    if (this.camera === null || this.viewWidth <= 0 || this.viewHeight <= 0) {
      return
    }
    if (this.viewPreset === 'top') {
      this.orbitDistance = this.computeTopFitDistance()
    } else if (this.viewPreset === 'orbit') {
      this.orbitDistance = this.computeOrbitFitDistance()
    }
    this.applyCamera()
  }

  private setViewPreset(preset: string): void {
    this.viewPreset = preset
    if (preset === 'top') {
      this.orbitTarget = { x: HOUSE_CENTER_X, y: 0, z: HOUSE_CENTER_Z }
      this.orbitYaw = 0
      this.orbitPitch = Math.PI / 2
      this.orbitDistance = this.computeTopFitDistance()
      this.applyCamera()
      return
    }
    if (preset === 'orbit') {
      this.orbitTarget = { x: HOUSE_CENTER_X, y: 0, z: HOUSE_CENTER_Z }
      this.orbitYaw = 0.55
      this.orbitPitch = 55 * Math.PI / 180
      this.orbitDistance = this.computeOrbitFitDistance()
      this.applyCamera()
      return
    }
    if (preset === 'inside') {
      this.insideEye = { x: 3.1, y: 1.6, z: -5.1 }
      this.insideYaw = 0
      this.insidePitch = 0
      this.insideFov = DECOR_FOV_Y
      this.applyCamera()
    }
  }

  private enterViewMode(): void {
    this.cameraMode = 'view'
    this.armedAssetId = ''
    this.selectedItemId = ''
    this.selectedItemName = ''
    this.resetDragPreview()
    this.surfaceTouchDown = false
    this.surfaceTouchMoved = false
    this.setViewPreset('orbit')
  }

  private exitViewMode(): void {
    this.cameraMode = 'decor'
    this.setViewPreset('top')
  }

  private toggleCameraMode(): void {
    if (this.cameraMode === 'view') {
      this.exitViewMode()
    } else {
      this.enterViewMode()
    }
  }

  private zoomByFactor(factor: number): void {
    if (this.camera === null) {
      return
    }
    if (this.viewPreset === 'inside') {
      this.insideFov = this.clamp(this.insideFov * factor, 30 * Math.PI / 180, 80 * Math.PI / 180)
    } else {
      this.orbitDistance = this.clamp(this.orbitDistance * factor, 2.5, 60)
    }
    this.applyCamera()
  }

  private touchDistance(a: TouchObject, b: TouchObject): number {
    const dx: number = a.x - b.x
    const dy: number = a.y - b.y
    return Math.sqrt(dx * dx + dy * dy)
  }

  private rotateCamera(dx: number, dy: number): void {
    if (this.viewPreset === 'inside') {
      this.insideYaw -= dx * 0.004
      this.insidePitch = this.clamp(this.insidePitch - dy * 0.004, -1.3, 1.3)
      this.applyCamera()
      return
    }
    if (this.viewPreset === 'top') {
      this.viewPreset = 'orbit'
      this.orbitPitch = Math.PI / 2 - 0.05
      this.orbitDistance = Math.max(this.orbitDistance, this.computeOrbitFitDistance())
    }
    this.orbitYaw -= dx * 0.005
    this.orbitPitch = this.clamp(this.orbitPitch + dy * 0.005, 0.2, 1.52)
    this.applyCamera()
  }

  private panCamera(dx: number, dy: number): void {
    if (this.viewPreset === 'inside') {
      return
    }
    const scale: number = 2 * this.orbitDistance * Math.tan(DECOR_FOV_Y / 2) /
      Math.max(1, this.viewHeight)
    const rightX: number = Math.cos(this.orbitYaw)
    const rightZ: number = -Math.sin(this.orbitYaw)
    const forwardX: number = -Math.sin(this.orbitYaw)
    const forwardZ: number = -Math.cos(this.orbitYaw)
    this.orbitTarget.x = this.clamp(
      this.orbitTarget.x - rightX * dx * scale + forwardX * dy * scale, -1.5, 14.0)
    this.orbitTarget.z = this.clamp(
      this.orbitTarget.z - rightZ * dx * scale + forwardZ * dy * scale, -10.5, 1.5)
    this.applyCamera()
  }

  private async setCenterFromScreen(localX: number, localY: number): Promise<void> {
    if (this.cameraMode !== 'view' || this.viewPreset === 'inside' ||
      this.viewWidth <= 0 || this.viewHeight <= 0) {
      return
    }
    const nx: number = Math.min(0.999, Math.max(0.001, localX / this.viewWidth))
    const ny: number = Math.min(0.999, Math.max(0.001, localY / this.viewHeight))
    const floorPoint: Position3 | null = await this.raycastFloor({ x: nx, y: ny })
    if (floorPoint !== null) {
      this.orbitTarget = { x: floorPoint.x, y: floorPoint.y, z: floorPoint.z }
      this.applyCamera()
    }
  }

  private handleCameraTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.cameraTouchActive = true
      this.cameraMoved = false
      this.cameraFingerCount = event.touches.length
      this.cameraTapCandidate = event.touches.length === 1
      if (event.touches.length > 0) {
        this.cameraLastX = event.touches[0].x
        this.cameraLastY = event.touches[0].y
        this.cameraStartX = event.touches[0].x
        this.cameraStartY = event.touches[0].y
      }
      if (event.touches.length >= 2) {
        this.cameraLastDistance = this.touchDistance(event.touches[0], event.touches[1])
        this.cameraLastMidX = (event.touches[0].x + event.touches[1].x) / 2
        this.cameraLastMidY = (event.touches[0].y + event.touches[1].y) / 2
        this.cameraTapCandidate = false
      }
      return
    }
    if (!this.cameraTouchActive) {
      return
    }
    if (event.type === TouchType.Move) {
      if (event.touches.length === 0) {
        return
      }
      if (event.touches.length >= 2) {
        const t0: TouchObject = event.touches[0]
        const t1: TouchObject = event.touches[1]
        const distance: number = this.touchDistance(t0, t1)
        const midX: number = (t0.x + t1.x) / 2
        const midY: number = (t0.y + t1.y) / 2
        if (this.cameraFingerCount < 2) {
          this.cameraLastDistance = distance
          this.cameraLastMidX = midX
          this.cameraLastMidY = midY
          this.cameraFingerCount = 2
          this.cameraTapCandidate = false
          return
        }
        if (this.cameraLastDistance > 0) {
          const scale: number = distance / this.cameraLastDistance
          if (Math.abs(scale - 1) > 0.01) {
            this.zoomByFactor(1 / scale)
            this.cameraMoved = true
          }
        }
        const dx: number = midX - this.cameraLastMidX
        const dy: number = midY - this.cameraLastMidY
        if (Math.abs(dx) + Math.abs(dy) > 1) {
          this.panCamera(dx, dy)
          this.cameraMoved = true
        }
        this.cameraLastDistance = distance
        this.cameraLastMidX = midX
        this.cameraLastMidY = midY
        this.cameraFingerCount = 2
        return
      }
      if (this.cameraFingerCount !== 1) {
        this.cameraLastX = event.touches[0].x
        this.cameraLastY = event.touches[0].y
        this.cameraFingerCount = 1
        return
      }
      const touch: TouchObject = event.touches[0]
      const dx: number = touch.x - this.cameraLastX
      const dy: number = touch.y - this.cameraLastY
      if (Math.abs(dx) + Math.abs(dy) > 1) {
        this.rotateCamera(dx, dy)
        this.cameraMoved = true
      }
      this.cameraLastX = touch.x
      this.cameraLastY = touch.y
      return
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      const wasTap: boolean = this.cameraTapCandidate && !this.cameraMoved &&
        event.type === TouchType.Up
      const tapX: number = this.cameraStartX
      const tapY: number = this.cameraStartY
      this.cameraTouchActive = false
      this.cameraTapCandidate = false
      this.cameraMoved = false
      this.cameraFingerCount = 0
      if (wasTap) {
        this.setCenterFromScreen(tapX, tapY)
      }
    }
  }

  private cameraHint(): string {
    if (this.viewPreset === 'inside') {
      return '拖动环视 · 双指缩放 · 点“俯视/3D”切回外景'
    }
    return '拖动旋转 · 双指缩放/平移中心 · 点地面设中心'
  }

  private presetFontColor(preset: string): string {
    return this.viewPreset === preset ? '#FFF9F0' : '#5A3D26'
  }

  private presetBgColor(preset: string): string {
    return this.viewPreset === preset ? '#B96A37' : '#FFF9F0'
  }

  private handleTouch(event: TouchEvent): void {
    if (this.viewWidth <= 0 || this.viewHeight <= 0) {
      return
    }
    if (this.cameraMode === 'view') {
      this.handleCameraTouch(event)
      return
    }
    if (event.type === TouchType.Down) {
      if (event.touches.length === 0) {
        return
      }
      this.surfaceTouchDown = true
      this.surfaceTouchMoved = false
      this.surfaceTouchStartX = event.touches[0].x
      this.surfaceTouchStartY = event.touches[0].y
      return
    }
    if (event.type === TouchType.Move) {
      if (!this.surfaceTouchDown || event.touches.length === 0) {
        return
      }
      if (this.armedAssetId.length > 0 || this.selectedItemId.length === 0) {
        return
      }
      const touch: TouchObject = event.touches[0]
      if (touch.x < 0 || touch.y < 0 || touch.x > this.viewWidth || touch.y > this.viewHeight) {
        return
      }
      const distance: number = Math.abs(touch.x - this.surfaceTouchStartX) +
        Math.abs(touch.y - this.surfaceTouchStartY)
      if (!this.surfaceTouchMoved && distance < 8) {
        return
      }
      this.surfaceTouchMoved = true
      this.queueDragMove(touch.x, touch.y)
      return
    }
    if (event.type === TouchType.Cancel) {
      this.surfaceTouchDown = false
      this.surfaceTouchMoved = false
      this.dragMovePending = false
      this.saveLayout()
      return
    }
    if (event.type !== TouchType.Up) {
      return
    }
    const moved: boolean = this.surfaceTouchMoved
    this.surfaceTouchDown = false
    this.surfaceTouchMoved = false
    if (moved) {
      this.saveLayout()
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

  private queueDragMove(x: number, y: number): void {
    this.dragMoveX = Math.min(0.999, Math.max(0.001, x / this.viewWidth))
    this.dragMoveY = Math.min(0.999, Math.max(0.001, y / this.viewHeight))
    this.dragMovePending = true
    if (!this.dragMoveBusy) {
      this.flushDragMove()
    }
  }

  private async flushDragMove(): Promise<void> {
    if (this.dragMoveBusy) {
      return
    }
    this.dragMoveBusy = true
    try {
      while (this.dragMovePending) {
        const nx: number = this.dragMoveX
        const ny: number = this.dragMoveY
        this.dragMovePending = false
        if (this.busy) {
          break
        }
        const point: Position3 | null = await this.raycastFloor({ x: nx, y: ny })
        if (point !== null) {
          this.moveSelected(point, false)
        }
      }
    } catch (error) {
      console.error('HouseDecorPage', `drag move failed: ${JSON.stringify(error)}`)
    } finally {
      this.dragMoveBusy = false
      if (!this.surfaceTouchDown) {
        this.saveLayout()
      }
    }
  }

  private resetDragPreview(): void {
    this.draggingAssetId = ''
    this.dragAssetName = ''
    this.dragThumbPath = ''
    this.dragWindowX = 0
    this.dragWindowY = 0
    this.cardTouchAssetId = ''
    this.cardTouchMoved = false
  }

  private windowPointInView(windowX: number, windowY: number): boolean {
    return this.viewWidth > 0 && this.viewHeight > 0 &&
      windowX >= this.viewLeft && windowX <= this.viewLeft + this.viewWidth &&
      windowY >= this.viewTop && windowY <= this.viewTop + this.viewHeight
  }

  private handleCatalogTouch(item: DecorFurnitureDef, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (event.touches.length === 0) {
        return
      }
      if (this.cameraMode === 'view') {
        this.exitViewMode()
      }
      const touch: TouchObject = event.touches[0]
      this.cardTouchAssetId = item.id
      this.cardTouchStartX = touch.windowX
      this.cardTouchStartY = touch.windowY
      this.cardTouchMoved = false
      event.stopPropagation()
      return
    }
    if (this.cardTouchAssetId !== item.id) {
      return
    }
    if (event.type === TouchType.Move) {
      if (event.touches.length === 0) {
        return
      }
      const touch: TouchObject = event.touches[0]
      if (!this.cardTouchMoved) {
        const distance: number = Math.abs(touch.windowX - this.cardTouchStartX) +
          Math.abs(touch.windowY - this.cardTouchStartY)
        if (distance < 10) {
          return
        }
        this.cardTouchMoved = true
        this.armedAssetId = item.id
        this.selectedItemId = ''
        this.selectedItemName = ''
        this.draggingAssetId = item.id
        this.dragAssetName = item.name
        this.dragThumbPath = item.thumbPath
        event.stopPropagation()
      }
      this.dragWindowX = touch.windowX
      this.dragWindowY = touch.windowY
      return
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      let touch: TouchObject | null = null
      if (event.changedTouches.length > 0) {
        touch = event.changedTouches[0]
      } else if (event.touches.length > 0) {
        touch = event.touches[0]
      }
      const moved: boolean = this.cardTouchMoved
      this.cardTouchAssetId = ''
      this.cardTouchMoved = false
      if (!moved) {
        if (event.type === TouchType.Up) {
          this.toggleArm(item.id)
        }
        return
      }
      if (event.type === TouchType.Up && touch !== null) {
        this.dropCatalogItem(item.id, touch.windowX, touch.windowY)
      } else {
        this.resetDragPreview()
      }
    }
  }

  private async dropCatalogItem(assetId: string, windowX: number, windowY: number): Promise<void> {
    if (!this.windowPointInView(windowX, windowY) || this.busy) {
      this.resetDragPreview()
      return
    }
    const nx: number = Math.min(0.999, Math.max(0.001,
      (windowX - this.viewLeft) / this.viewWidth))
    const ny: number = Math.min(0.999, Math.max(0.001,
      (windowY - this.viewTop) / this.viewHeight))
    this.busy = true
    try {
      const floorPoint: Position3 | null = await this.raycastFloor({ x: nx, y: ny })
      if (floorPoint !== null) {
        await this.placeItem(assetId, floorPoint.x, floorPoint.y, floorPoint.z)
      }
    } catch (error) {
      console.error('HouseDecorPage', `drop failed: ${JSON.stringify(error)}`)
    } finally {
      this.busy = false
      this.resetDragPreview()
    }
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

  private moveSelected(point: Position3, persist: boolean = true): void {
    const record: DecorPlacedItem | null = this.findPlaced(this.selectedItemId)
    if (record === null) {
      return
    }
    record.node.position = { x: point.x, y: point.y, z: point.z }
    record.x = point.x
    record.y = point.y
    record.z = point.z
    if (persist) {
      this.saveLayout()
    }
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
    .onTouch((event: TouchEvent): void => {
      this.handleCatalogTouch(item, event)
    })
    .accessibilityText('选择' + item.name + '，可点击后点地面，或直接拖进小屋')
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

      Text(this.cameraMode === 'view' ? '视角模式 · 点“装修”回到摆放' : '点选后点地面，或直接把家具拖进小屋')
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

          Text(this.cameraMode === 'view' ?
            '拖动旋转 · 双指缩放/平移中心 · 点地面设中心。\n点“室内”进入屋子内部查看。' :
            '点已放家具选中，再点地面移动或按住拖动。\n也可以把家具卡片拖进小屋。\n点左上角「视角」可旋转、缩放或进入室内。')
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
      if (this.cameraMode === 'view') {
        Text(this.cameraHint())
          .fontSize(12)
          .fontColor('#5A3D26')
          .layoutWeight(1)
          .maxLines(2)
      } else if (this.armedAssetId.length > 0) {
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
        Text('点右侧家具，或拖到小屋里摆放')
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
  private DragPreview() {
    Column({ space: 2 }) {
      Image($rawfile(this.dragThumbPath))
        .width(64)
        .height(64)
        .objectFit(ImageFit.Contain)
      Text(this.dragAssetName)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor('#4B3523')
        .maxLines(1)
      Text('松手放下')
        .fontSize(9)
        .fontColor('#9B7D61')
    }
    .padding({ left: 8, right: 8, top: 8, bottom: 6 })
    .backgroundColor('#FFF9F0')
    .borderRadius(14)
    .border({ width: 1.5, color: '#B96A37' })
    .shadow({ radius: 14, color: '#402B1A12', offsetY: 6 })
    .position({
      x: this.dragWindowX - this.rootLeft - 40,
      y: this.dragWindowY - this.rootTop - 76
    })
    .hitTestBehavior(HitTestMode.None)
    .opacity(0.96)
  }

  @Builder
  private ViewToolbar() {
    Row({ space: 6 }) {
      Button(this.cameraMode === 'view' ? '装修' : '视角')
        .fontSize(11)
        .height(28)
        .padding({ left: 9, right: 9 })
        .fontColor(this.cameraMode === 'view' ? '#FFF9F0' : '#5A3D26')
        .backgroundColor(this.cameraMode === 'view' ? '#B96A37' : '#FFF9F0')
        .onClick((): void => {
          this.toggleCameraMode()
        })
      if (this.cameraMode === 'view') {
        Button('俯视')
          .fontSize(11)
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontColor(this.presetFontColor('top'))
          .backgroundColor(this.presetBgColor('top'))
          .onClick((): void => {
            this.setViewPreset('top')
          })
        Button('3D')
          .fontSize(11)
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontColor(this.presetFontColor('orbit'))
          .backgroundColor(this.presetBgColor('orbit'))
          .onClick((): void => {
            this.setViewPreset('orbit')
          })
        Button('室内')
          .fontSize(11)
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontColor(this.presetFontColor('inside'))
          .backgroundColor(this.presetBgColor('inside'))
          .onClick((): void => {
            this.setViewPreset('inside')
          })
        Button('＋')
          .fontSize(14)
          .height(28)
          .padding({ left: 9, right: 9 })
          .fontColor('#5A3D26')
          .backgroundColor('#FFF9F0')
          .onClick((): void => {
            this.zoomByFactor(0.85)
          })
        Button('－')
          .fontSize(14)
          .height(28)
          .padding({ left: 9, right: 9 })
          .fontColor('#5A3D26')
          .backgroundColor('#FFF9F0')
          .onClick((): void => {
            this.zoomByFactor(1.15)
          })
      }
    }
    .padding(6)
    .backgroundColor('#FFF9F0')
    .borderRadius(999)
    .border({ width: 1, color: '#E8D9C6' })
    .shadow({ radius: 10, color: '#402B1A12', offsetY: 4 })
    .position({ x: 8, y: 8 })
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
            this.viewLeft = newArea.globalPosition.x as number
            this.viewTop = newArea.globalPosition.y as number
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
      if (this.sceneOpt !== null) {
        this.ViewToolbar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4EBDD')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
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

      if (this.draggingAssetId.length > 0) {
        this.DragPreview()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4EBDD')
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      this.rootLeft = newArea.globalPosition.x as number
      this.rootTop = newArea.globalPosition.y as number
    })
  }
}


@Entry
@ComponentV2
struct HouseDecorPage {
  build() {
    Stack() {
      HouseDecorGame({
        onClose: (): void => {
          if (houseDecorPagePathStack !== null && houseDecorPagePathStack.size() > 0) {
            houseDecorPagePathStack.pop()
          } else {
            router.back()
          }
        }
      })
    }
    .width('100%')
    .height('100%')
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
