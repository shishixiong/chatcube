/**
 * RadarChart - 能力雷达图（学习看板用）
 *
 * 为什么单独成一个组件：Canvas 是命令式绘制，必须自己管重绘；
 * 把角度计算、网格、标签都收在这里，看板页只负责传数据。
 *
 * 三条设计纪律：
 * 1. 只有 ≥3 条轴才画雷达。2 条轴的多边形退化成一条线，
 *    看上去像「能力塌了」，比不画更误导人 —— 语文只有认/写两维，故不在此组件范围内。
 * 2. level = -1 表示该维度不考察，画成空轴 + 灰标签（不是 0 分）。
 * 3. tries = 0 表示考察了但没测过，标签显示「—」而不是 0。两者不能混为「弱」。
 */

import { DimensionAxis } from '../../models/LearningDashboardModels'
import { withColorAlpha } from '../../utils/ColorAlphaUtils'

const GRID_RINGS: number = 3
const LABEL_PAD: number = 22
const MIN_AXES: number = 3

@ComponentV2
export struct RadarChart {
  @Param axes: DimensionAxis[] = []
  /** 数据多边形描边/填充主色 */
  @Param accent: string = '#4E8FE0'
  /** 轴标签与刻度数字颜色 */
  @Param labelColor: string = '#6F6A60'
  /** 网格线颜色 */
  @Param gridColor: string = '#E5E0D6'
  @Param maxLevel: number = 5
  @Param emptyText: string = '暂无练习数据'

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private canvasW: number = 0
  private canvasH: number = 0

  @Monitor('axes')
  onAxesChanged(): void {
    this.redraw()
  }

  private redraw(): void {
    const ctx: CanvasRenderingContext2D = this.ctx
    const w: number = this.canvasW
    const h: number = this.canvasH
    if (w <= 0 || h <= 0) {
      return
    }
    ctx.clearRect(0, 0, w, h)

    const axes: DimensionAxis[] = this.axes
    const cx: number = w / 2
    const cy: number = h / 2 + 2
    if (axes.length < MIN_AXES) {
      ctx.font = '12vp sans-serif'
      ctx.fillStyle = this.labelColor
      ctx.textAlign = 'center'
      ctx.textBaseline = 'middle'
      ctx.fillText(this.emptyText, cx, cy)
      return
    }

    const radius: number = Math.min(w, h) / 2 - LABEL_PAD
    if (radius <= 10) {
      return
    }

    this.drawGrid(ctx, axes.length, cx, cy, radius)
    this.drawDataPolygon(ctx, axes, cx, cy, radius)
    this.drawLabels(ctx, axes, cx, cy, radius)
  }

  /** 同心多边形网格 + 轴线 */
  private drawGrid(ctx: CanvasRenderingContext2D, axisCount: number, cx: number, cy: number,
    radius: number): void {
    ctx.lineWidth = 1
    for (let ring = 1; ring <= GRID_RINGS; ring++) {
      const ringRadius: number = radius * (ring / GRID_RINGS)
      ctx.strokeStyle = this.gridColor
      ctx.beginPath()
      for (let i = 0; i < axisCount; i++) {
        const point: number[] = polarPoint(cx, cy, ringRadius, axisAngle(i, axisCount))
        if (i === 0) {
          ctx.moveTo(point[0], point[1])
        } else {
          ctx.lineTo(point[0], point[1])
        }
      }
      ctx.closePath()
      ctx.stroke()
    }

    ctx.strokeStyle = this.gridColor
    for (let i = 0; i < axisCount; i++) {
      const point: number[] = polarPoint(cx, cy, radius, axisAngle(i, axisCount))
      ctx.beginPath()
      ctx.moveTo(cx, cy)
      ctx.lineTo(point[0], point[1])
      ctx.stroke()
    }
  }

  /** 数据多边形 + 顶点小圆点 */
  private drawDataPolygon(ctx: CanvasRenderingContext2D, axes: DimensionAxis[], cx: number, cy: number,
    radius: number): void {
    let hasSample: boolean = false
    const points: number[][] = []
    for (let i = 0; i < axes.length; i++) {
      const axis: DimensionAxis = axes[i]
      const rawLevel: number = axis.level < 0 ? 0 : axis.level
      if (axis.level >= 0 && axis.tries > 0) {
        hasSample = true
      }
      const scaled: number = radius * (rawLevel / this.maxLevel)
      const point: number[] = polarPoint(cx, cy, scaled, axisAngle(i, axes.length))
      points.push(point)
    }
    if (!hasSample) {
      return
    }

    ctx.beginPath()
    for (let i = 0; i < points.length; i++) {
      if (i === 0) {
        ctx.moveTo(points[i][0], points[i][1])
      } else {
        ctx.lineTo(points[i][0], points[i][1])
      }
    }
    ctx.closePath()
    ctx.fillStyle = withColorAlpha(this.accent, '38')
    ctx.fill()
    ctx.strokeStyle = this.accent
    ctx.lineWidth = 2
    ctx.stroke()

    for (let i = 0; i < points.length; i++) {
      ctx.beginPath()
      ctx.arc(points[i][0], points[i][1], 3, 0, Math.PI * 2)
      ctx.fillStyle = this.accent
      ctx.fill()
    }
  }

  /** 轴标签：维度名 + 等级；未测显示「—」 */
  private drawLabels(ctx: CanvasRenderingContext2D, axes: DimensionAxis[], cx: number, cy: number,
    radius: number): void {
    ctx.font = '12vp sans-serif'
    ctx.textAlign = 'center'
    ctx.textBaseline = 'middle'
    for (let i = 0; i < axes.length; i++) {
      const axis: DimensionAxis = axes[i]
      const angle: number = axisAngle(i, axes.length)
      const point: number[] = polarPoint(cx, cy, radius + LABEL_PAD * 0.62, angle)
      const notExamined: boolean = axis.level < 0
      const untested: boolean = !notExamined && axis.tries <= 0
      ctx.fillStyle = notExamined ? this.gridColor : this.labelColor
      let text: string = axis.label
      if (notExamined) {
        text = `${axis.label}·未开`
      } else if (untested) {
        text = `${axis.label} —`
      } else {
        text = `${axis.label} ${axis.level}`
      }
      ctx.fillText(text, point[0], point[1])
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height('100%')
      .onReady(() => {
        this.redraw()
      })
      .onAreaChange((_old: Area, now: Area) => {
        this.canvasW = now.width as number
        this.canvasH = now.height as number
        this.redraw()
      })
  }
}

/** 第 i 条轴的角度：从正上方（-90°）开始顺时针均分 */
function axisAngle(index: number, axisCount: number): number {
  return (Math.PI * 2 * index) / axisCount - Math.PI / 2
}

/** 极坐标 → 直角坐标，返回 [x, y] */
function polarPoint(cx: number, cy: number, radius: number, angle: number): number[] {
  const point: number[] = [cx + Math.cos(angle) * radius, cy + Math.sin(angle) * radius]
  return point
}
