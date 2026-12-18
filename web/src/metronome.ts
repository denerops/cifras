/** Click track matching the Mac metronome: accented downbeat, 40–240 BPM, 1–8 beats. */

const MIN_BPM = 40;
const MAX_BPM = 240;

export function clampBPM(value: number): number {
  return Math.max(MIN_BPM, Math.min(MAX_BPM, Math.round(value)));
}

export function clampBeats(value: number): number {
  return Math.max(1, Math.min(8, Math.round(value)));
}

export class WebMetronome {
  bpm = 90;
  beats = 4;
  running = false;
  beat = 0;
  onChange: () => void = () => {};

  private ctx: AudioContext | null = null;
  private timer = 0;
  private nextTime = 0;
  private nextIndex = 0;
  private taps: number[] = [];

  setBPM(value: number) {
    this.bpm = clampBPM(value);
  }

  setBeats(value: number) {
    this.beats = clampBeats(value);
    if (this.beat > this.beats) this.beat = 1;
  }

  /** Average interval of taps inside 2.5s, same window as the Mac. */
  tap(): number | null {
    const now = performance.now();
    this.taps = this.taps.filter((stamp) => now - stamp < 2500);
    this.taps.push(now);
    if (this.taps.length < 2) return null;
    const average = (now - this.taps[0]) / (this.taps.length - 1);
    if (average <= 0) return null;
    return clampBPM(60_000 / average);
  }

  toggle() {
    if (this.running) this.stop();
    else this.start();
  }

  start() {
    if (this.running) return;
    const ctx = this.context();
    void ctx.resume();
    this.running = true;
    this.beat = 0;
    this.nextIndex = 0;
    this.nextTime = ctx.currentTime + 0.05;
    this.timer = window.setInterval(() => this.pump(), 25);
    this.pump();
    this.onChange();
  }

  stop() {
    if (!this.running && this.beat === 0) return;
    this.running = false;
    window.clearInterval(this.timer);
    this.beat = 0;
    this.onChange();
  }

  private context(): AudioContext {
    if (!this.ctx) this.ctx = new AudioContext();
    return this.ctx;
  }

  private pump() {
    const ctx = this.ctx;
    if (!this.running || !ctx) return;
    const horizon = ctx.currentTime + 0.12;
    while (this.nextTime < horizon) {
      const beat = (this.nextIndex % this.beats) + 1;
      this.click(this.nextTime, beat === 1);
      const when = this.nextTime;
      const shown = beat;
      window.setTimeout(() => {
        if (!this.running) return;
        this.beat = shown;
        this.onChange();
      }, Math.max(0, (when - ctx.currentTime) * 1000));
      this.nextTime += 60 / this.bpm;
      this.nextIndex += 1;
    }
  }

  private click(time: number, accent: boolean) {
    const ctx = this.ctx;
    if (!ctx) return;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = "sine";
    osc.frequency.value = accent ? 1760 : 980;
    gain.gain.setValueAtTime(accent ? 0.5 : 0.28, time);
    gain.gain.exponentialRampToValueAtTime(0.001, time + (accent ? 0.055 : 0.038));
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(time);
    osc.stop(time + 0.08);
  }
}
