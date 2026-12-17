# 泡泡龙音频素材

`generate.mjs` 用纯数学合成生成 `entry/src/main/resources/rawfile/bubble/` 下的 WAV：

- `bgm_bubble_loop.wav`：8 小节、100BPM、C 大调的儿童向循环 BGM（钟琴主旋律 + 暖垫 + 轻低音），19.2 秒
- `sfx_fire.wav`：发射
- `sfx_bounce.wav`：撞墙
- `sfx_pop.wav`：泡泡爆破
- `sfx_drop.wav`：悬空泡泡掉落
- `sfx_stick.wav`：贴住但没消
- `sfx_swap.wav`：换泡泡
- `sfx_hint.wav`：小提示
- `sfx_win.wav`：通关
- `sfx_lose.wav`：失败

全部 44.1kHz / 16-bit / 单声道 PCM，原创合成，无第三方素材。BGM 用循环缓冲写尾巴（boundary 约 0.001），可无缝循环。

重新生成：

```bash
node tools/bubble-audio/generate.mjs
```

播放侧：`services/BubbleShooterAudioService.ets` 用系统 `SoundPool` 从 rawfile 读取并播放；BGM 循环、反馈音并发，卡片关闭时释放。
