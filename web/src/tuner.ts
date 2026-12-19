/** Microphone tuner matching the iOS pitch window: A4 = 440, 70–1200 Hz. */

const NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
const MIN_HZ = 70;
const MAX_HZ = 1200;
const SILENCE_RMS = 0.012;

export interface TunerReading {
  hasSignal: boolean;
  frequency: number | null;
  noteName: string;
  octave: number | null;
  cents: number;
}

export class WebTuner {
  reading: TunerReading = emptyReading();
  permissionDenied = false;
  errorMessage = "";
  running = false;
  onChange: () => void = () => {};

  private stream: MediaStream | null = null;
  private ctx: AudioContext | null = null;
  private analyser: AnalyserNode | null = null;
  private frame = 0;
  private buffer = new Float32Array(4096);

  async start() {
    if (this.running) return;
    this.permissionDenied = false;
    this.errorMessage = "";
    try {
      this.stream = await Promise.race([
        navigator.mediaDevices.getUserMedia({ audio: true }),
        new Promise<never>((_, reject) => {
          window.setTimeout(() => reject(new Error("timeout")), 4000);
        }),
      ]);
    } catch {
      this.permissionDenied = true;
      this.errorMessage = "Permita o microfone para usar o afinador.";
      this.onChange();
      return;
    }
    this.ctx = new AudioContext();
    if (this.ctx.state === "suspended") await this.ctx.resume();
    const source = this.ctx.createMediaStreamSource(this.stream);
    this.analyser = this.ctx.createAnalyser();
    this.analyser.fftSize = 4096;
    source.connect(this.analyser);
    this.buffer = new Float32Array(this.analyser.fftSize);
    this.running = true;
    this.tick();
  }

  stop() {
    this.running = false;
    if (this.frame) cancelAnimationFrame(this.frame);
    this.frame = 0;
    this.stream?.getTracks().forEach((track) => track.stop());
    this.stream = null;
    void this.ctx?.close();
    this.ctx = null;
    this.analyser = null;
    this.reading = emptyReading();
  }

  private tick = () => {
    if (!this.running || !this.analyser || !this.ctx) return;
    this.analyser.getFloatTimeDomainData(this.buffer);
    this.reading = detect(this.buffer, this.ctx.sampleRate);
    this.onChange();
    this.frame = requestAnimationFrame(this.tick);
  };
}

export function stringFrequency(semitone: number, octave: number): number {
  const midi = (octave + 1) * 12 + semitone;
  return 440 * 2 ** ((midi - 69) / 12);
}

export function centsFrom(frequency: number, targetHz: number): number {
  let cents = 1200 * Math.log2(frequency / targetHz);
  while (cents > 600) cents -= 1200;
  while (cents < -600) cents += 1200;
  return cents;
}

function emptyReading(): TunerReading {
  return { hasSignal: false, frequency: null, noteName: "—", octave: null, cents: 0 };
}

function detect(buffer: Float32Array, sampleRate: number): TunerReading {
  let sum = 0;
  for (const sample of buffer) sum += sample * sample;
  const rms = Math.sqrt(sum / buffer.length);
  if (rms < SILENCE_RMS) return emptyReading();

  const frequency = autocorrelate(buffer, sampleRate);
  if (frequency == null) return emptyReading();
  const midi = 12 * Math.log2(frequency / 440) + 69;
  const rounded = Math.round(midi);
  const cents = (midi - rounded) * 100;
  const noteIndex = ((rounded % 12) + 12) % 12;
  return {
    hasSignal: true,
    frequency,
    noteName: NOTE_NAMES[noteIndex] ?? "—",
    octave: Math.floor(rounded / 12) - 1,
    cents: Math.max(-50, Math.min(50, cents)),
  };
}

function autocorrelate(buffer: Float32Array, sampleRate: number): number | null {
  const size = buffer.length;
  const minLag = Math.floor(sampleRate / MAX_HZ);
  const maxLag = Math.min(Math.floor(sampleRate / MIN_HZ), size - 1);
  let bestLag = -1;
  let best = 0;
  for (let lag = minLag; lag <= maxLag; lag += 1) {
    let corr = 0;
    for (let i = 0; i < size - lag; i += 1) corr += buffer[i]! * buffer[i + lag]!;
    if (corr > best) {
      best = corr;
      bestLag = lag;
    }
  }
  if (bestLag < 0 || best < 0.01) return null;
  return sampleRate / bestLag;
}
