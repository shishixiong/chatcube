import { describe, it, expect } from '@ohos/hypium'
import { YearbookAudioPolicy } from '../../../../main/ets/utils/YearbookAudioPolicy'

export default function yearbookAudioPolicyTest() {
  describe('mute reset on release', () => {
    it('released policy is unmuted so next start proceeds', 0, () => {
      const policy = new YearbookAudioPolicy()
      policy.muted = true
      policy.markReleased()
      const token = policy.beginStart()
      expect(policy.muted).assertFalse()
      expect(token >= 0).assertTrue()
    })
    it('beginStart returns -1 while muted', 0, () => {
      const policy = new YearbookAudioPolicy()
      policy.muted = true
      const token = policy.beginStart()
      expect(token).assertEqual(-1)
    })
  })

  describe('stale start token after release', () => {
    it('token from before release is no longer current', 0, () => {
      const policy = new YearbookAudioPolicy()
      const token = policy.beginStart()
      expect(policy.isTokenCurrent(token)).assertTrue()
      policy.markReleased()
      expect(policy.isTokenCurrent(token)).assertFalse()
    })
    it('fresh start after release gets a current token', 0, () => {
      const policy = new YearbookAudioPolicy()
      const first = policy.beginStart()
      policy.markReleased()
      const second = policy.beginStart()
      expect(first === second).assertFalse()
      expect(policy.isTokenCurrent(second)).assertTrue()
      expect(policy.isTokenCurrent(-1)).assertFalse()
    })
  })

  describe('volume policy', () => {
    it('muted -> 0, ducked keeps medium 0.22, normal -> 0.3', 0, () => {
      const policy = new YearbookAudioPolicy()
      expect(policy.targetVolume()).assertEqual(0.3)
      policy.ducked = true
      expect(policy.targetVolume()).assertEqual(0.22)
      policy.muted = true
      expect(policy.targetVolume()).assertEqual(0)
    })
  })
}
