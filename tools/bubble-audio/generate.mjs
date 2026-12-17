/**
 * 泡泡龙音频素材生成器（一次性资产管线）
 *
 * 输出：entry/src/main/resources/rawfile/bubble/*.wav
 * 运行：node tools/bubble-audio/generate.mjs
 *
 * 全部为纯合成原创音频（无第三方素材）：BGM 为 8 小节 100BPM C 大调儿歌风格循环，
 * 音效覆盖发射、撞墙、爆破、悬空掉落、贴住、换泡泡、提示、通关、失败。
 * 44.1kHz / 16-bit / 单声道 PCM，可直接给 SoundPool 循环和并发播放。
 */

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const SAMPLE_RATE = 44100
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')
const OUT_DIR = path.join(ROOT, 'entry/src/main/resources/rawfile/bubble')
const TAU = Math.PI * 2

fs.mkdirSync(OUT_DIR, { recursive: true })

const NOTE_OFFSETS = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 }

/** 音名 → 频率，例如 C4 = 261.63Hz */
function hz(name) {
  const match = /^([A-G])(\d)$/.exec(name)
  if (!match) {
    throw new Error('bad note name: ' + name)
  }
  const semitone = NOTE_OFFSETS[match[1]]
  const octave = Number(match[2])
  const midi = 12 * (octave + 1) + semitone
  return 440 * Math.pow(2, (midi - 69) / 12)
}

function clamp01(value) {
  return Math.max(0, Math.min(1, value))
}

function deterministicRandom(seed) {
  let state = seed | 0
  return function next() {
    state = (state + 0x6D2B79F5) | 0
    let t = state
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t = t ^ (t + Math.imul(t ^ (t >>> 7), t | 61))
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function waveform(wave, phase) {
  if (wave === 'triangle') {
    return (2 / Math.PI) * Math.asin(Math.sin(phase))
  }
  return Math.sin(phase)
}

/** 一个静态频率的加法合成音，可写入循环缓冲（尾巴绕回开头，保证 BGM 无缝） */
function addVoice(buffer, startSec, freq, opts) {
  const {
    partials,
    durationSec,
    gain,
    attackSec = 0.004,
    wave = 'sine',
    envelope = 'decay',
    releaseSec = 0.12,
    circular = false
  } = opts
  const totalSamples = Math.floor(durationSec * SAMPLE_RATE)
  const start = Math.round(startSec * SAMPLE_RATE)
  for (let i = 0; i < totalSamples; i++) {
    const t = i / SAMPLE_RATE
    let env
    if (envelope === 'pad') {
      if (t < attackSec) {
        env = t / attackSec
      } else if (t > durationSec - releaseSec) {
        env = Math.max(0, (durationSec - t) / releaseSec)
      } else {
        env = 1
      }
    } else {
      if (t < attackSec) {
        env = t / attackSec
      } else {
        env = Math.exp(-5 * (t - attackSec) / durationSec)
      }
      if (t > durationSec - 0.01) {
        env *= Math.max(0, (durationSec - t) / 0.01)
      }
    }
    if (env <= 0) {
      continue
    }
    let sample = 0
    for (const partial of partials) {
      sample += waveform(partial.wave ?? wave, TAU * partial.ratio * freq * t) * partial.gain
    }
    sample = sample * env * gain
    let index = start + i
    if (index >= buffer.length) {
      if (!circular) {
        break
      }
      index %= buffer.length
    }
    buffer[index] += sample
  }
}

function bellVoices(ratio = 1) {
  return [
    { ratio: 1 * ratio, gain: 0.55, wave: 'sine' },
    { ratio: 2 * ratio, gain: 0.16, wave: 'sine' },
    { ratio: 2.76 * ratio, gain: 0.10, wave: 'sine' },
    { ratio: 4 * ratio, gain: 0.05, wave: 'sine' }
  ]
}

function addBell(buffer, startSec, freq, gain, durationSec, circular = false) {
  addVoice(buffer, startSec, freq, {
    partials: bellVoices(),
    durationSec,
    gain,
    attackSec: 0.004,
    circular
  })
}

/** 频率滑音（发射、撞墙、掉落） */
function addSweep(buffer, startSec, durationSec, startFreq, endFreq, gain, opts) {
  const {
    wave = 'sine',
    attackSec = 0.004,
    decay = 18,
    circular = false,
    volume = 1
  } = opts
  const totalSamples = Math.floor(durationSec * SAMPLE_RATE)
  const start = Math.round(startSec * SAMPLE_RATE)
  let phase = 0
  for (let i = 0; i < totalSamples; i++) {
    const t = i / SAMPLE_RATE
    const ratio = Math.pow(endFreq / startFreq, t / durationSec)
    const freq = startFreq * ratio
    phase += TAU * freq / SAMPLE_RATE
    let env = t < attackSec ? t / attackSec : Math.exp(-decay * (t - attackSec))
    env *= Math.max(0, (durationSec - t) / 0.02)
    sampleAdd(buffer, start + i, waveform(wave, phase) * env * gain * volume, circular)
  }
}

function addNoise(buffer, startSec, durationSec, gain, seed, circular = false) {
  const next = deterministicRandom(seed)
  const totalSamples = Math.floor(durationSec * SAMPLE_RATE)
  const start = Math.round(startSec * SAMPLE_RATE)
  let last = 0
  for (let i = 0; i < totalSamples; i++) {
    const t = i / SAMPLE_RATE
    const raw = next() * 2 - 1
    // 一个极简的低通，让噪声不像白噪那么刺耳
    last = last * 0.78 + raw * 0.22
    const env = t < 0.003 ? t / 0.003 : Math.exp(-32 * (t - 0.003))
    sampleAdd(buffer, start + i, last * env * gain, circular)
  }
}

function sampleAdd(buffer, index, value, circular) {
  if (index < 0) {
    return
  }
  if (index >= buffer.length) {
    if (!circular) {
      return
    }
    index %= buffer.length
  }
  buffer[index] += value
}

function normalize(buffer, peak) {
  let max = 0
  for (let i = 0; i < buffer.length; i++) {
    const abs = Math.abs(buffer[i])
    if (abs > max) {
      max = abs
    }
  }
  if (max <= 0) {
    return
  }
  const scale = peak / max
  for (let i = 0; i < buffer.length; i++) {
    buffer[i] *= scale
  }
}

function rms(buffer) {
  let sum = 0
  for (let i = 0; i < buffer.length; i++) {
    sum += buffer[i] * buffer[i]
  }
  return Math.sqrt(sum / buffer.length)
}

function writeWav(fileName, buffer, peak) {
  normalize(buffer, peak)
  const dataSize = buffer.length * 2
  const out = Buffer.alloc(44 + dataSize)
  out.write('RIFF', 0)
  out.writeUInt32LE(36 + dataSize, 4)
  out.write('WAVE', 8)
  out.write('fmt ', 12)
  out.writeUInt32LE(16, 16)
  out.writeUInt16LE(1, 20)
  out.writeUInt16LE(1, 22)
  out.writeUInt32LE(SAMPLE_RATE, 24)
  out.writeUInt32LE(SAMPLE_RATE * 2, 28)
  out.writeUInt16LE(2, 32)
  out.writeUInt16LE(16, 34)
  out.write('data', 36)
  out.writeUInt32LE(dataSize, 40)
  for (let i = 0; i < buffer.length; i++) {
    const sample = Math.max(-1, Math.min(1, buffer[i]))
    out.writeInt16LE(Math.round(sample * 32767), 44 + i * 2)
  }
  const filePath = path.join(OUT_DIR, fileName)
  fs.writeFileSync(filePath, out)
  const duration = buffer.length / SAMPLE_RATE
  const boundaryJump = Math.abs(buffer[0] - buffer[buffer.length - 1])
  console.log(
    `${fileName.padEnd(24)} ${duration.toFixed(2)}s  peak ${peak.toFixed(2)}  rms ${rms(buffer).toFixed(3)}  boundary ${boundaryJump.toFixed(3)}`
  )
}

function makeBuffer(seconds) {
  return new Float32Array(Math.round(seconds * SAMPLE_RATE))
}

// ─────────────────────────────────────────────────────────────
// BGM：8 小节，100BPM，C 大调。音乐盒/钟琴主旋律 + 暖垫 + 轻低音。
// 音符总长度不是问题，尾巴会按循环缓冲绕回开头。
// ─────────────────────────────────────────────────────────────

const BPM = 100
const BEAT_SEC = 60 / BPM
const BAR_SEC = BEAT_SEC * 4
const BAR_COUNT = 8
const BGM_SECONDS = BAR_SEC * BAR_COUNT

const CHORDS = [
  { notes: ['C3', 'E3', 'G3'], bass: 'C2', fifth: 'G2' },
  { notes: ['F3', 'A3', 'C4'], bass: 'F2', fifth: 'C3' },
  { notes: ['C3', 'E3', 'G3'], bass: 'C2', fifth: 'G2' },
  { notes: ['G3', 'B3', 'D4'], bass: 'G2', fifth: 'D3' },
  { notes: ['A3', 'C4', 'E4'], bass: 'A2', fifth: 'E3' },
  { notes: ['F3', 'A3', 'C4'], bass: 'F2', fifth: 'C3' },
  { notes: ['G3', 'B3', 'D4'], bass: 'G2', fifth: 'D3' },
  { notes: ['C3', 'E3', 'G3'], bass: 'C2', fifth: 'G2' }
]

/** 每小节旋律：[音名, 拍数]；每小节总拍数 = 4 */
const MELODY = [
  [['E5', 0.5], ['G5', 0.5], ['C6', 1], ['G5', 0.5], ['E5', 0.5], ['D5', 0.5], ['E5', 0.5]],
  [['F5', 0.5], ['A5', 0.5], ['C6', 1], ['A5', 0.5], ['F5', 0.5], ['G5', 0.5], ['A5', 0.5]],
  [['G5', 0.5], ['E5', 0.5], ['C5', 1], ['D5', 0.5], ['E5', 0.5], ['G5', 1]],
  [['D5', 0.5], ['G5', 0.5], ['B5', 1], ['A5', 0.5], ['G5', 0.5], ['D5', 1]],
  [['A4', 0.5], ['C5', 0.5], ['E5', 1], ['D5', 0.5], ['C5', 0.5], ['A4', 1]],
  [['F5', 0.5], ['A5', 0.5], ['C6', 1], ['A5', 0.5], ['G5', 0.5], ['F5', 1]],
  [['G5', 0.5], ['B5', 0.5], ['D6', 1], ['B5', 0.5], ['A5', 0.5], ['G5', 1]],
  [['E5', 0.5], ['D5', 0.5], ['C5', 1], ['E5', 0.5], ['G5', 0.5], ['C5', 1]]
]

function buildBgm() {
  const buffer = new Float32Array(Math.round(BGM_SECONDS * SAMPLE_RATE))
  for (let bar = 0; bar < BAR_COUNT; bar++) {
    const barStart = bar * BAR_SEC
    const chord = CHORDS[bar]
    // 暖垫：三个和弦音，轻微失谐的双声部，慢起慢收
    for (const note of chord.notes) {
      const freq = hz(note)
      for (const detune of [0.998, 1.002]) {
        addVoice(buffer, barStart, freq * detune, {
          partials: [{ ratio: 1, gain: 0.5 }],
          durationSec: BAR_SEC,
          gain: 0.045,
          attackSec: 0.35,
          envelope: 'pad',
          releaseSec: 0.45,
          circular: true
        })
      }
    }
    // 低音：每小节第 1 拍根音、第 3 拍五度
    addVoice(buffer, barStart, hz(chord.bass), {
      partials: [{ ratio: 1, gain: 0.7 }, { ratio: 2, gain: 0.12 }],
      durationSec: 1.15,
      gain: 0.16,
      attackSec: 0.012,
      circular: true
    })
    addVoice(buffer, barStart + 2 * BEAT_SEC, hz(chord.fifth), {
      partials: [{ ratio: 1, gain: 0.65 }, { ratio: 2, gain: 0.1 }],
      durationSec: 1.0,
      gain: 0.10,
      attackSec: 0.012,
      circular: true
    })
    // 主旋律：钟琴音色
    let beatCursor = 0
    for (const item of MELODY[bar]) {
      addBell(buffer, barStart + beatCursor * BEAT_SEC, hz(item[0]), 0.30, 0.85, true)
      beatCursor += item[1]
    }
  }
  return buffer
}

// ─────────────────────────────────────────────────────────────
// 反馈音
// ─────────────────────────────────────────────────────────────

function buildFire() {
  const buffer = makeBuffer(0.22)
  addSweep(buffer, 0, 0.16, 280, 780, 0.55, { wave: 'sine', decay: 22 })
  addSweep(buffer, 0, 0.14, 560, 1560, 0.16, { wave: 'sine', decay: 26 })
  addNoise(buffer, 0, 0.055, 0.08, 11)
  addSweep(buffer, 0, 0.08, 130, 110, 0.10, { wave: 'triangle', decay: 18 })
  return buffer
}

function buildBounce() {
  const buffer = makeBuffer(0.15)
  addSweep(buffer, 0, 0.125, 560, 320, 0.55, { wave: 'sine', decay: 30 })
  addNoise(buffer, 0, 0.012, 0.05, 23)
  return buffer
}

function buildPop() {
  const buffer = makeBuffer(0.32)
  addBell(buffer, 0, hz('C6'), 0.55, 0.26)
  addBell(buffer, 0, hz('G5'), 0.22, 0.24)
  addNoise(buffer, 0, 0.014, 0.12, 31)
  addSweep(buffer, 0, 0.045, 1500, 900, 0.12, { wave: 'sine', decay: 40 })
  return buffer
}

function buildDrop() {
  const buffer = makeBuffer(0.48)
  addSweep(buffer, 0, 0.44, 900, 280, 0.50, { wave: 'sine', decay: 9 })
  addSweep(buffer, 0, 0.40, 450, 140, 0.18, { wave: 'triangle', decay: 9 })
  addBell(buffer, 0, hz('E5'), 0.22, 0.22)
  return buffer
}

function buildStick() {
  const buffer = makeBuffer(0.12)
  addVoice(buffer, 0, 180, {
    partials: [{ ratio: 1, gain: 0.6 }, { ratio: 2, gain: 0.15 }],
    durationSec: 0.10,
    gain: 0.45,
    attackSec: 0.003
  })
  addNoise(buffer, 0, 0.012, 0.08, 41)
  return buffer
}

function buildSwap() {
  const buffer = makeBuffer(0.22)
  addBell(buffer, 0, 660, 0.32, 0.16)
  addBell(buffer, 0.07, 880, 0.28, 0.16)
  return buffer
}

function buildHint() {
  const buffer = makeBuffer(0.42)
  addBell(buffer, 0, hz('C6'), 0.30, 0.28)
  addBell(buffer, 0.11, hz('G6'), 0.24, 0.30)
  return buffer
}

function buildWin() {
  const buffer = makeBuffer(1.35)
  const notes = ['C5', 'E5', 'G5', 'C6']
  for (let i = 0; i < notes.length; i++) {
    addBell(buffer, i * 0.13, hz(notes[i]), 0.34, 0.65)
  }
  // 最后一个明亮的大三和弦
  for (const note of ['C5', 'E5', 'G5', 'C6']) {
    addVoice(buffer, 0.58, hz(note), {
      partials: bellVoices(),
      durationSec: 0.72,
      gain: 0.15,
      attackSec: 0.01
    })
  }
  return buffer
}

function buildLose() {
  const buffer = makeBuffer(0.95)
  const notes = ['G4', 'E4', 'C4']
  for (let i = 0; i < notes.length; i++) {
    addVoice(buffer, i * 0.19, hz(notes[i]), {
      partials: [{ ratio: 1, gain: 0.55 }, { ratio: 2, gain: 0.14 }, { ratio: 3, gain: 0.05 }],
      durationSec: 0.48,
      gain: 0.30,
      attackSec: 0.01
    })
  }
  return buffer
}

// ─────────────────────────────────────────────────────────────
// 写出
// ─────────────────────────────────────────────────────────────

const bgm = buildBgm()
normalize(bgm, 0.82)
writeWav('bgm_bubble_loop.wav', bgm, 0.82)
writeWav('sfx_fire.wav', buildFire(), 0.88)
writeWav('sfx_bounce.wav', buildBounce(), 0.86)
writeWav('sfx_pop.wav', buildPop(), 0.9)
writeWav('sfx_drop.wav', buildDrop(), 0.85)
writeWav('sfx_stick.wav', buildStick(), 0.8)
writeWav('sfx_swap.wav', buildSwap(), 0.82)
writeWav('sfx_hint.wav', buildHint(), 0.86)
writeWav('sfx_win.wav', buildWin(), 0.9)
writeWav('sfx_lose.wav', buildLose(), 0.8)
