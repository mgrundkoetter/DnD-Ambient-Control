// Procedural soundscapes for the scenes, synthesized live with Web Audio (no audio files).
// Sound.play(id) crossfades to a soundscape. Sound.cue(name, value) lets it follow the lamp's light, e.g. thunder on a flash.
// Sound.moment(name) and Sound.countdown(seconds) play as layers over it.

const Sound = (() => {
  let ctx, master, reverb;
  let current = null;           // { id, fade, wet, nodes, timers }
  let countdown = null;         // layer of the running countdown
  let volume = 0.6;
  let muted = false;

  const rand = (a, b) => a + Math.random() * (b - a);

  // Only the Mac app reports light cues. Elsewhere, cued sounds run on their own timer.

  const cued = !!window.webkit?.messageHandlers?.lamp;
  const pick = list => list[Math.floor(Math.random() * list.length)];

  function init() {
    if (!ctx) {
      ctx = new AudioContext();
      master = ctx.createGain();
      master.gain.value = muted ? 0 : volume;
      const limiter = ctx.createDynamicsCompressor();
      limiter.threshold.value = -14;
      limiter.knee.value = 6;
      limiter.ratio.value = 4;
      limiter.attack.value = 0.005;
      limiter.release.value = 0.3;
      master.connect(limiter).connect(ctx.destination);
      reverb = ctx.createConvolver();
      reverb.buffer = impulse(3.5, 2.8);
      reverb.connect(master);
    }
    ctx.resume();
  }

  // Buffers

  function impulse(seconds, decay) {
    const len = ctx.sampleRate * seconds, buf = ctx.createBuffer(2, len, ctx.sampleRate);
    for (let ch = 0; ch < 2; ch++) {
      const d = buf.getChannelData(ch);
      for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, decay);
    }
    return buf;
  }

  const noiseCache = {};
  function noise(color) {
    if (noiseCache[color]) return noiseCache[color];
    const len = ctx.sampleRate * 8, buf = ctx.createBuffer(1, len, ctx.sampleRate), d = buf.getChannelData(0);
    let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0, last = 0;
    for (let i = 0; i < len; i++) {
      const w = Math.random() * 2 - 1;
      if (color === "white") d[i] = w;
      else if (color === "brown") { last = (last + 0.02 * w) / 1.02; d[i] = last * 3.5; }
      else {
        b0 = 0.99886 * b0 + w * 0.0555179; b1 = 0.99332 * b1 + w * 0.0750759; b2 = 0.969 * b2 + w * 0.153852;
        b3 = 0.8665 * b3 + w * 0.3104856; b4 = 0.55 * b4 + w * 0.5329522; b5 = -0.7616 * b5 - w * 0.016898;
        d[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11; b6 = w * 0.115926;
      }
    }
    return noiseCache[color] = buf;
  }

  // Building blocks. Each takes the soundscape `s` so its nodes and timers stop with it.

  function out(s, pan = 0) {
    const p = ctx.createStereoPanner();
    p.pan.value = pan;
    p.connect(s.fade);
    return p;
  }

  function bed(s, color, filter, level) {
    const src = ctx.createBufferSource();
    src.buffer = noise(color);
    src.loop = true;
    src.loopStart = rand(0, 4);
    const f = ctx.createBiquadFilter();
    Object.assign(f, { type: filter.type });
    f.frequency.value = filter.freq;
    f.Q.value = filter.Q ?? 0.7;
    const g = ctx.createGain();
    g.gain.value = level;
    src.connect(f).connect(g).connect(out(s));
    src.start(0, rand(0, 6));
    s.nodes.push(src);
    return { filter: f, gain: g };
  }

  function lfo(s, param, rate, depth) {
    const osc = ctx.createOscillator(), g = ctx.createGain();
    osc.frequency.value = rate;
    g.gain.value = depth;
    osc.connect(g).connect(param);
    osc.start();
    s.nodes.push(osc);
  }

  function drone(s, freqs, { type = "sine", level = 0.05, cutoff = 900, detune = 8 } = {}) {
    const f = ctx.createBiquadFilter();
    f.type = "lowpass";
    f.frequency.value = cutoff;
    const g = ctx.createGain();
    g.gain.value = level;
    f.connect(g).connect(out(s));
    for (const hz of freqs) for (const cents of [-detune, detune]) {
      const osc = ctx.createOscillator();
      Object.assign(osc, { type });
      osc.frequency.value = hz;
      osc.detune.value = cents;
      osc.connect(f);
      osc.start();
      s.nodes.push(osc);
    }
    lfo(s, f.frequency, 0.05, cutoff * 0.3);
    lfo(s, g.gain, 0.08, level * 0.3);
  }

  /** Repeats fn at random intervals until the soundscape stops. */
  function every(s, minMs, maxMs, fn) {
    const tick = () => { fn(); s.timers.push(setTimeout(tick, rand(minMs, maxMs))); };
    s.timers.push(setTimeout(tick, rand(0, maxMs)));
  }

  /** Step sequencer scheduled on the audio clock, so drums stay tight. */
  function sequence(s, bpm, steps, fn) {
    const step = 60 / bpm / 4;
    let next = ctx.currentTime + 0.1, i = 0;
    s.timers.push(setInterval(() => {
      while (next < ctx.currentTime + 0.15) {
        if (steps[i % steps.length]) fn(steps[i % steps.length], next);
        next += step;
        i++;
      }
    }, 40));
  }

  function envelope(param, t, peak, attack, release) {
    param.setValueAtTime(0.0001, t);
    param.exponentialRampToValueAtTime(peak, t + attack);
    param.exponentialRampToValueAtTime(0.0001, t + attack + release);
  }

  function burst(s, { color = "white", type = "highpass", freq = 2000, level = 0.2, dur = 0.02, pan = rand(-0.6, 0.6), t = ctx.currentTime, dest }) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noise(color);
    Object.assign(f, { type });
    f.frequency.value = freq;
    envelope(g.gain, t, level, 0.002, dur);
    src.connect(f).connect(g).connect(dest ?? out(s, pan));
    src.start(t, rand(0, 6), dur + 0.05);
  }

  function tone(s, { freq, to = freq, type = "sine", level = 0.1, attack = 0.005, dur = 0.2, pan = 0, t = ctx.currentTime, dest }) {
    const osc = ctx.createOscillator(), g = ctx.createGain();
    Object.assign(osc, { type });
    osc.frequency.setValueAtTime(freq, t);
    if (to !== freq) osc.frequency.exponentialRampToValueAtTime(to, t + attack + dur);
    envelope(g.gain, t, level, attack, dur);
    osc.connect(g).connect(dest ?? out(s, pan));
    osc.start(t);
    osc.stop(t + attack + dur + 0.05);
  }

  // Sound events

  const crackle = (s, level, t) => burst(s, { freq: rand(1500, 5000), level: level * rand(0.3, 1), dur: rand(0.004, 0.03), t });

  function chirp(s) {
    const base = rand(2400, 4500), pan = rand(-0.8, 0.8);
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(2, 6)); i < n; i++) {
      const dur = rand(0.05, 0.11);
      tone(s, { freq: base * rand(0.85, 1.15), to: base * rand(0.7, 1.4), level: rand(0.03, 0.07), dur, pan, t });
      t += dur + rand(0.03, 0.09);
    }
  }

  const clink = s => {
    const f = rand(2400, 3400), pan = rand(-0.7, 0.7);
    tone(s, { freq: f, level: 0.04, dur: 0.5, pan });
    tone(s, { freq: f * 1.47, level: 0.025, dur: 0.35, pan });
  };

  const drip = s => tone(s, { freq: rand(1300, 2200), to: rand(300, 500), level: 0.12, dur: 0.12, pan: rand(-0.7, 0.7) });

  function cricket(s) {
    const freq = rand(4200, 4800), pan = rand(-0.9, 0.9);
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(3, 6)); i < n; i++, t += 0.035) {
      tone(s, { freq, level: 0.015, attack: 0.003, dur: 0.02, pan, t });
    }
  }

  /** Hoo … hoo-hoo */
  function owl(s) {
    const pan = rand(-0.8, 0.8), t = ctx.currentTime;
    for (const [dt, freq] of [[0, 400], [0.6, 380], [0.85, 360]]) {
      tone(s, { freq, to: freq * 0.9, level: 0.05, attack: 0.05, dur: 0.25, pan, t: t + dt });
    }
  }

  /** Two falling notes from far away. */
  function cuckoo(s) {
    const pan = rand(-0.9, 0.9), t = ctx.currentTime;
    tone(s, { freq: 700, level: 0.025, attack: 0.02, dur: 0.25, pan, t });
    tone(s, { freq: 560, level: 0.025, attack: 0.02, dur: 0.35, pan, t: t + 0.35 });
  }

  /** Inharmonic partials with a long decay. */
  function bell(s) {
    const base = rand(180, 240), pan = rand(-0.4, 0.4);
    for (const [ratio, level] of [[1, 0.06], [2, 0.03], [2.76, 0.025], [5.4, 0.012]]) {
      tone(s, { freq: base * ratio, level, attack: 0.005, dur: 6 / ratio, pan });
    }
  }

  /** Filtered noise sweeping from one frequency to another. */
  function whoosh(s, from, to, dur, level, t = ctx.currentTime) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noise("pink");
    f.type = "bandpass";
    f.Q.value = 1.5;
    f.frequency.setValueAtTime(from, t);
    f.frequency.exponentialRampToValueAtTime(to, t + dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(level, t + dur * 0.6);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    src.connect(f).connect(g).connect(out(s));
    src.start(t, rand(0, 6), dur + 0.05);
  }

  /** Wood under strain: a slow train of friction ticks. */
  function creak(s) {
    const freq = rand(500, 900), pan = rand(-0.7, 0.7);
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(15, 30)); i < n; i++, t += rand(0.012, 0.03)) {
      burst(s, { type: "bandpass", freq: freq * rand(0.95, 1.05), level: 0.05, dur: 0.015, pan, t });
    }
  }

  function bubbles(s, low = 300, high = 900, level = 0.06) {
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(1, 5)); i < n; i++) {
      tone(s, { freq: rand(low, low * 1.5), to: rand(high * 0.7, high), level, dur: rand(0.04, 0.1), pan: rand(-0.5, 0.5), t });
      t += rand(0.05, 0.25);
    }
  }

  const PENTATONIC = [1047, 1175, 1319, 1568, 1760, 2093, 2349];
  const chime = (s, t) => tone(s, { freq: pick(PENTATONIC), level: 0.035, attack: 0.01, dur: rand(1.5, 3), pan: rand(-0.8, 0.8), t });

  function whisper(s) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain(), t = ctx.currentTime;
    src.buffer = noise("white");
    f.type = "bandpass";
    f.frequency.value = rand(1800, 3500);
    f.Q.value = 4;
    g.gain.setValueAtTime(0, t);
    g.gain.linearRampToValueAtTime(0.05, t + 0.8);
    g.gain.linearRampToValueAtTime(0, t + 2);
    src.connect(f).connect(g).connect(out(s, rand(-0.9, 0.9)));
    src.start(t, rand(0, 6), 2.1);
  }

  function drum(s, t, pitch, level) {
    tone(s, { freq: pitch * 2.5, to: pitch, level, attack: 0.003, dur: 0.45, t });
    burst(s, { type: "lowpass", freq: 1200, level: level * 0.4, dur: 0.05, pan: 0, t });
  }

  function rumble(s, level, seconds, { freq = rand(140, 240), delay = 0, dest } = {}) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    const t = ctx.currentTime + delay;
    src.buffer = noise("brown");
    f.type = "lowpass";
    f.frequency.value = freq;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(level, t + rand(0.15, 0.4));
    for (let x = 0.4; x < seconds; x += rand(0.15, 0.45)) {
      g.gain.linearRampToValueAtTime(level * rand(0.15, 1) * Math.pow(1 - x / seconds, 1.4), t + x);
    }
    g.gain.linearRampToValueAtTime(0, t + seconds);
    src.connect(f).connect(g).connect(dest ?? out(s));
    src.start(t, rand(0, 4), seconds + 0.1);
  }

  /** Soft saturation adds harmonics, so the low end stays audible on small speakers. */
  function lowBus(s) {
    if (s.lowBus) return s.lowBus;
    const shaper = ctx.createWaveShaper(), curve = new Float32Array(1024);
    for (let i = 0; i < curve.length; i++) curve[i] = Math.tanh(2.5 * (i / 511.5 - 1));
    shaper.curve = curve;
    shaper.oversample = "2x";
    shaper.connect(out(s));
    return s.lowBus = shaper;
  }

  /** A tearing crack: a quick cascade of snaps instead of one click. */
  function crack(s, t, level) {
    const dest = lowBus(s);
    for (let k = 0, n = Math.floor(rand(7, 13)); k < n; k++) {
      t += rand(0.008, 0.035);
      burst(s, { freq: rand(500, 2500), level: level * (1 - k / n) * rand(0.5, 1), dur: rand(0.03, 0.1), t, dest });
    }
  }

  /** The bright tear over a thunder crack, kept off the saturated low bus so it stays sharp. */
  function rip(s, t, level) {
    burst(s, { type: "highpass", freq: 1200, level, dur: rand(0.25, 0.4), pan: rand(-0.3, 0.3), t });
    for (let k = 0, n = Math.floor(rand(5, 9)); k < n; k++) {
      burst(s, { freq: rand(2500, 6000), level: level * rand(0.4, 0.9), dur: rand(0.01, 0.03), t: t + rand(0.02, 0.4) });
    }
  }

  function boom(s, t) {
    const dest = lowBus(s);
    burst(s, { color: "brown", type: "lowpass", freq: 130, level: 1.4, dur: rand(1.2, 2), t, dest });
    tone(s, { freq: 70, to: 30, level: 0.6, attack: 0.02, dur: 1.4, t, dest });
  }

  /** Thunder: a crack per flash, a deep boom with a late echo, and rumble that rolls across the room. */
  function thunderIn(s, flashes) {
    const dest = lowBus(s), now = ctx.currentTime;
    let t = now + 0.02;
    for (let i = 0; i < flashes; i++) {
      crack(s, t, i === 0 ? 1.5 : 1);
      rip(s, t, i === 0 ? 0.8 : 0.5);
      t += rand(0.15, 0.35);
    }
    burst(s, { color: "brown", type: "lowpass", freq: 150, level: 2.2, dur: rand(2, 3), t: now + 0.06, dest });
    tone(s, { freq: 60, to: 26, level: 1, attack: 0.02, dur: 2.2, t: now + 0.06, dest });
    burst(s, { color: "brown", type: "lowpass", freq: 110, level: 1.1, dur: rand(1.5, 2.5), t: now + rand(0.7, 1.3), dest });
    const side = Math.random() < 0.5 ? -1 : 1;
    rumble(s, 1.3, rand(8, 12), { freq: 110, delay: 0.2, dest });
    rumble(s, 0.9, rand(6, 9), { freq: 220, delay: rand(0.4, 0.8), dest: rolling(s, side, 8) });
    rumble(s, 0.45, rand(5, 7), { freq: 420, delay: rand(0.8, 1.5), dest: rolling(s, -side, 7) });
    duck(s, 0.3, 3);
  }

  /** A stereo position that drifts from one side across to the other. */
  function rolling(s, from, seconds) {
    const p = out(s, 0.8 * from), t = ctx.currentTime;
    p.pan.setValueAtTime(0.8 * from, t);
    p.pan.linearRampToValueAtTime(-0.6 * from, t + seconds);
    return p;
  }

  /** Pulls the soundscape's beds down under a loud sound, then lets them back in. */
  function duck(s, depth, seconds) {
    const t = ctx.currentTime;
    for (const [param, level] of s.beds ?? []) {
      param.cancelScheduledValues(t);
      param.setTargetAtTime(level * depth, t, 0.05);
      param.setTargetAtTime(level, t + seconds, 0.8);
    }
  }

  /** Lub-dub, timed like the lamp's heartbeat. */
  function heartbeat(s) {
    const dest = lowBus(s), t = ctx.currentTime;
    for (const [dt, level] of [[0, 0.8], [0.26, 0.5]]) {
      tone(s, { freq: 90, to: 45, level, attack: 0.008, dur: 0.16, t: t + dt, dest });
      burst(s, { color: "brown", type: "lowpass", freq: 200, level: level * 0.6, dur: 0.06, t: t + dt, dest });
    }
  }

  /** A rising zap for the portal's surge. */
  function surge(s) {
    tone(s, { freq: 200, to: 1600, type: "sawtooth", level: 0.04, attack: 0.01, dur: 0.5 });
    burst(s, { freq: 3000, level: 0.2, dur: 0.3, pan: 0 });
  }

  // Tavern crowd: pitched voices with shifting vowel formants, speaking in phrases

  const VOWELS = [[800, 1200], [500, 1900], [300, 2300], [500, 900], [350, 800], [650, 1700]];

  function voice(s, pan) {
    const osc = ctx.createOscillator(), f1 = ctx.createBiquadFilter(), f2 = ctx.createBiquadFilter();
    const g = ctx.createGain(), mix2 = ctx.createGain(), muffle = ctx.createBiquadFilter();
    const pitch = rand(95, 230), level = rand(0.035, 0.06);
    osc.type = "sawtooth";
    f1.type = f2.type = "bandpass";
    f1.Q.value = 6;
    f2.Q.value = 9;
    mix2.gain.value = 0.6;
    muffle.type = "lowpass";
    muffle.frequency.value = 2200;
    g.gain.value = 0;
    osc.connect(f1).connect(g);
    osc.connect(f2).connect(mix2).connect(g);
    g.connect(muffle).connect(out(s, pan));
    osc.start();
    s.nodes.push(osc);

    const phrase = () => {
      let t = ctx.currentTime + 0.05;
      for (let i = 0, n = Math.floor(rand(4, 15)); i < n; i++) {
        const dur = rand(0.09, 0.22), [v1, v2] = pick(VOWELS);
        osc.frequency.setTargetAtTime(pitch * rand(0.85, 1.25), t, 0.04);
        f1.frequency.setTargetAtTime(v1 * rand(0.9, 1.1), t, 0.02);
        f2.frequency.setTargetAtTime(v2 * rand(0.9, 1.1), t, 0.02);
        g.gain.setTargetAtTime(level * rand(0.6, 1), t, 0.015);
        g.gain.setTargetAtTime(0, t + dur * 0.75, 0.025);
        t += dur;
      }
      s.timers.push(setTimeout(phrase, (t - ctx.currentTime + rand(0.5, 3)) * 1000));
    };
    s.timers.push(setTimeout(phrase, rand(0, 2500)));
  }

  function laugh(s) {
    const pitch = rand(220, 320), pan = rand(-0.8, 0.8);
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(4, 8)); i < n; i++) {
      const f = pitch * (1 - i * 0.04);
      tone(s, { freq: f, to: f * 0.9, type: "sawtooth", level: 0.02, attack: 0.01, dur: 0.1, pan, t });
      burst(s, { type: "bandpass", freq: 1200, level: 0.03, dur: 0.08, pan, t });
      t += rand(0.13, 0.17);
    }
  }

  /** A mug set down on a wooden table. */
  const thunk = s => {
    const pan = rand(-0.7, 0.7);
    tone(s, { freq: rand(150, 220), to: 90, level: 0.12, dur: 0.12, pan });
    burst(s, { type: "bandpass", freq: rand(800, 1500), level: 0.08, dur: 0.04, pan });
  };

  // Soundscapes, keyed by scene id

  const SCAPES = {
    markt(s) {
      s.wet.gain.value = 0.1;
      bed(s, "pink", { type: "bandpass", freq: 600 }, 0.04);
      for (let i = 0; i < 12; i++) voice(s, rand(-1, 1));
      every(s, 4000, 10000, () => laugh(s));
      every(s, 3000, 9000, () => thunk(s));
      every(s, 2500, 8000, () => chirp(s));
    },
    lager(s) {
      s.wet.gain.value = 0.15;
      bed(s, "brown", { type: "lowpass", freq: 250 }, 0.12);
      every(s, 60, 500, () => crackle(s, 0.25));
      every(s, 400, 2500, () => cricket(s));
      every(s, 12000, 30000, () => owl(s));
    },
    morgen(s) {
      const wind = bed(s, "pink", { type: "bandpass", freq: 500 }, 0.04);
      lfo(s, wind.gain.gain, 0.05, 0.02);
      every(s, 3000, 10000, () => chirp(s));
      every(s, 12000, 30000, () => cuckoo(s));
    },
    tempel(s) {
      s.wet.gain.value = 1;
      drone(s, [65.4, 98, 130.8], { level: 0.04, cutoff: 600 });
      every(s, 4000, 9000, () => whisper(s));
      every(s, 15000, 30000, () => bell(s));
    },
    unterreich(s) {
      s.wet.gain.value = 0.9;
      drone(s, [46.2, 69.3], { type: "triangle", level: 0.06, cutoff: 250 });
      every(s, 900, 4000, () => drip(s));
      every(s, 2000, 7000, () => bubbles(s, 120, 380, 0.05));
      every(s, 10000, 25000, () => rumble(s, 0.35, 4));
    },
    schiff(s) {
      s.wet.gain.value = 0.2;
      const waves = bed(s, "brown", { type: "lowpass", freq: 500 }, 0.3);
      lfo(s, waves.gain.gain, 0.12, 0.2);
      lfo(s, waves.filter.frequency, 0.12, 250);
      const spray = bed(s, "pink", { type: "highpass", freq: 2000 }, 0.03);
      lfo(s, spray.gain.gain, 0.12, 0.025);
      every(s, 2000, 6000, () => creak(s));
    },
    portal(s) {
      s.wet.gain.value = 0.9;
      drone(s, [110, 116.5, 164.8], { type: "sawtooth", level: 0.025, cutoff: 700 });
      const swirl = bed(s, "pink", { type: "bandpass", freq: 900, Q: 2 }, 0.12);
      lfo(s, swirl.filter.frequency, 0.16, 600);
      every(s, 300, 1500, () => crackle(s, 0.08));
      s.cues = { surge: () => surge(s) };
      if (!cued) every(s, 5000, 12000, () => surge(s));
    },
    herzschlag(s) {
      s.wet.gain.value = 0.2;
      drone(s, [36.7, 55], { level: 0.05, cutoff: 200 });
      s.cues = { beat: () => heartbeat(s) };
      if (!cued) every(s, 1100, 1100, () => heartbeat(s));
    },
    taverne(s) {
      s.wet.gain.value = 0.45;
      bed(s, "brown", { type: "lowpass", freq: 300 }, 0.04);
      for (let i = 0; i < 8; i++) voice(s, rand(-0.9, 0.9));
      every(s, 5000, 14000, () => laugh(s));
      every(s, 1500, 6000, () => clink(s));
      every(s, 2500, 8000, () => thunk(s));
      every(s, 200, 1200, () => crackle(s, 0.1));
    },
    kamin(s) {
      const roar = bed(s, "brown", { type: "lowpass", freq: 320 }, 0.3);
      lfo(s, roar.gain.gain, 0.15, 0.1);
      every(s, 25, 220, () => crackle(s, 0.3));
      every(s, 1500, 5000, () => burst(s, { freq: 700, level: 0.4, dur: 0.06 }));
    },
    kerzen(s) {
      bed(s, "brown", { type: "lowpass", freq: 200 }, 0.06);
      every(s, 150, 1100, () => crackle(s, 0.12));
    },
    tag(s) {
      const wind = bed(s, "pink", { type: "bandpass", freq: 600 }, 0.06);
      lfo(s, wind.gain.gain, 0.07, 0.03);
      every(s, 2000, 7000, () => chirp(s));
    },
    wald(s) {
      const leaves = bed(s, "pink", { type: "bandpass", freq: 1800, Q: 0.5 }, 0.1);
      lfo(s, leaves.gain.gain, 0.09, 0.06);
      lfo(s, leaves.filter.frequency, 0.05, 500);
      bed(s, "brown", { type: "lowpass", freq: 300 }, 0.06);
      every(s, 600, 3000, () => chirp(s));
    },
    dungeon(s) {
      s.wet.gain.value = 0.9;
      drone(s, [41.2, 55], { level: 0.1, cutoff: 300 });
      const draft = bed(s, "pink", { type: "bandpass", freq: 250 }, 0.07);
      lfo(s, draft.gain.gain, 0.06, 0.04);
      every(s, 1200, 5000, () => drip(s));
    },
    unterwasser(s) {
      s.wet.gain.value = 0.6;
      const deep = bed(s, "brown", { type: "lowpass", freq: 350 }, 0.45);
      lfo(s, deep.filter.frequency, 0.1, 150);
      every(s, 700, 3000, () => bubbles(s));
    },
    magie(s) {
      s.wet.gain.value = 0.8;
      drone(s, [220, 277.2, 329.6], { level: 0.03, cutoff: 1500 });
      every(s, 500, 2500, () => chime(s));
    },
    gift(s) {
      s.wet.gain.value = 0.5;
      drone(s, [65.4, 69.3], { type: "triangle", level: 0.07, cutoff: 320 });
      every(s, 200, 1200, () => bubbles(s, 140, 420, 0.07));
      every(s, 4000, 9000, () => whisper(s));
    },
    gewitter(s) {
      s.wet.gain.value = 0.45;
      const rain = bed(s, "pink", { type: "highpass", freq: 700 }, 0.28);
      const wind = bed(s, "pink", { type: "bandpass", freq: 400 }, 0.09);
      lfo(s, wind.gain.gain, 0.08, 0.06);
      s.beds = [[rain.gain.gain, 0.28], [wind.gain.gain, 0.09]];
      s.cues = { flash: n => thunderIn(s, n) };
      if (!cued) every(s, 8000, 20000, () => thunderIn(s, Math.ceil(rand(0, 3))));
    },
    kampf(s) {
      drone(s, [73.4, 110], { type: "sawtooth", level: 0.03, cutoff: 500 });
      sequence(s, 132, [1, 0, 0.5, 0, 0.8, 0, 0.5, 0.5, 1, 0, 0.5, 0, 0.8, 0.4, 0.6, 0.4], (v, t) => drum(s, t, 70, 0.4 * v));
    },
    boss(s) {
      s.wet.gain.value = 0.5;
      drone(s, [55, 58.3, 82.4], { type: "sawtooth", level: 0.035, cutoff: 400 });
      sequence(s, 90, [1, 0, 0, 0.5, 0, 0, 1, 0, 1, 0, 0.4, 0, 0, 0.6, 0, 0], (v, t) => drum(s, t, 45, 0.6 * v));
      every(s, 9000, 16000, () => rumble(s, 0.5, 3));
    },
  };

  // Moments, keyed like the lamp's

  const MOMENTS = {
    fireball(s) {
      const t = ctx.currentTime + 0.4, dest = lowBus(s);
      whoosh(s, 300, 2500, 0.5, 0.25);
      burst(s, { color: "brown", type: "lowpass", freq: 300, level: 1.2, dur: 1.4, t, dest });
      tone(s, { freq: 90, to: 35, level: 0.5, attack: 0.01, dur: 1, t, dest });
      for (let i = 0; i < 25; i++) crackle(s, 0.2, t + rand(0, 1.2));
    },
    heal(s) {
      s.wet.gain.value = 0.7;
      [1047, 1319, 1568, 2093].forEach((freq, i) => {
        tone(s, { freq, level: 0.05, attack: 0.01, dur: 1.8, pan: rand(-0.5, 0.5), t: ctx.currentTime + i * 0.12 });
      });
      whoosh(s, 3000, 6000, 1.2, 0.05);
    },
    trap(s) {
      const t = ctx.currentTime;
      crack(s, t, 0.8);
      tone(s, { freq: 160, to: 120, type: "square", level: 0.06, attack: 0.002, dur: 0.25, t });
      rumble(s, 0.6, 2, { delay: 0.05, dest: lowBus(s) });
    },
    teleport(s) {
      s.wet.gain.value = 0.6;
      whoosh(s, 3000, 300, 0.4, 0.2);
      tone(s, { freq: 300, to: 2400, type: "sawtooth", level: 0.03, attack: 0.01, dur: 0.6 });
      tone(s, { freq: 1760, level: 0.04, attack: 0.01, dur: 1.2, t: ctx.currentTime + 0.5 });
    },
    nat20(s) {
      s.wet.gain.value = 0.5;
      const t = ctx.currentTime;
      for (const [freq, dt, dur] of [[523, 0, 0.12], [659, 0.14, 0.12], [784, 0.28, 0.12], [1047, 0.42, 1]]) {
        tone(s, { freq, type: "triangle", level: 0.08, attack: 0.01, dur, t: t + dt });
        tone(s, { freq, type: "sawtooth", level: 0.02, attack: 0.01, dur, t: t + dt });
      }
      for (let i = 0; i < 6; i++) chime(s, t + 0.5 + i * 0.1);
    },
    nat1(s) {
      const t = ctx.currentTime;
      for (const [freq, to, dt, dur] of [[392, 370, 0, 0.35], [370, 349, 0.4, 0.35], [349, 330, 0.8, 0.35], [330, 294, 1.2, 1.1]]) {
        tone(s, { freq, to, type: "sawtooth", level: 0.04, attack: 0.03, dur, t: t + dt });
      }
    },

    // Spells

    lightningbolt(s) {
      const t = ctx.currentTime + 0.02;
      crack(s, t, 1.5);
      rip(s, t, 0.9);
      boom(s, t + 0.05);
      rumble(s, 0.8, 3, { freq: 160, delay: 0.2, dest: lowBus(s) });
    },
    chainlightning(s) {
      const t = ctx.currentTime + 0.02;
      for (let i = 0; i < 4; i++) {
        crack(s, t + i * 0.14, i === 0 ? 1.4 : 1);
        rip(s, t + i * 0.14, 0.5);
      }
      boom(s, t + 0.05);
      rumble(s, 0.7, 2.5, { freq: 180, delay: 0.5, dest: lowBus(s) });
    },
    witchbolt(s) {
      const t = ctx.currentTime;
      rip(s, t, 0.5);
      tone(s, { freq: 110, to: 95, type: "sawtooth", level: 0.05, attack: 0.05, dur: 2.2, t });
      tone(s, { freq: 223, to: 190, type: "square", level: 0.015, attack: 0.05, dur: 2.2, t });
      for (let i = 0; i < 45; i++) crackle(s, 0.25, t + rand(0, 2.3));
    },
    icestorm(s) {
      const t = ctx.currentTime;
      whoosh(s, 3000, 1200, 2.6, 0.12);
      for (let i = 0; i < 140; i++) burst(s, { type: "bandpass", freq: rand(2000, 5000), level: rand(0.05, 0.2), dur: rand(0.005, 0.02), t: t + rand(0, 2.5) });
      for (let i = 0; i < 12; i++) burst(s, { type: "lowpass", freq: 300, level: rand(0.2, 0.5), dur: 0.05, t: t + rand(0, 2.5) });
    },
    tidalwave(s) {
      const t = ctx.currentTime, crash = t + 0.8, dest = lowBus(s);
      whoosh(s, 150, 900, 0.9, 0.35);
      burst(s, { color: "brown", type: "lowpass", freq: 400, level: 1.3, dur: 1.4, t: crash, dest });
      tone(s, { freq: 80, to: 40, level: 0.4, attack: 0.02, dur: 1, t: crash, dest });
      burst(s, { color: "pink", type: "highpass", freq: 1800, level: 0.3, dur: 2, t: crash + 0.05, dest: rolling(s, Math.random() < 0.5 ? -1 : 1, 2.5) });
    },
    earthquake(s) {
      const t = ctx.currentTime, dest = lowBus(s);
      rumble(s, 1.4, 3.5, { freq: 90, dest });
      rumble(s, 0.8, 3, { freq: 200, delay: 0.3, dest });
      tone(s, { freq: 45, to: 32, level: 0.5, attack: 0.3, dur: 3, t, dest });
      for (let i = 0; i < 4; i++) crack(s, t + rand(0.3, 2.5), 0.6);
    },
    poisonspray(s) {
      const t = ctx.currentTime;
      burst(s, { type: "highpass", freq: 2500, level: 0.35, dur: 0.9, pan: 0, t });
      whoosh(s, 1200, 400, 1, 0.1);
      [0.5, 0.9, 1.3].forEach(dt => s.timers.push(setTimeout(() => bubbles(s, 180, 500, 0.05), dt * 1000)));
    },
    acidsplash(s) {
      const t = ctx.currentTime;
      burst(s, { type: "lowpass", freq: 900, level: 0.6, dur: 0.25, pan: 0, t });
      for (let i = 0; i < 60; i++) burst(s, { freq: rand(4000, 8000), level: rand(0.02, 0.08), dur: rand(0.005, 0.02), t: t + 0.15 + rand(0, 1.6) });
    },
    coneofcold(s) {
      s.wet.gain.value = 0.6;
      const t = ctx.currentTime;
      whoosh(s, 4000, 700, 1.2, 0.25);
      burst(s, { type: "highpass", freq: 5000, level: 0.12, dur: 1.3, pan: 0, t });
      for (let i = 0; i < 8; i++) tone(s, { freq: rand(2500, 4200), level: 0.02, attack: 0.002, dur: rand(0.4, 1), pan: rand(-0.8, 0.8), t: t + 0.3 + rand(0, 0.8) });
    },
    thunderwave(s) {
      const t = ctx.currentTime;
      crack(s, t, 1.2);
      boom(s, t + 0.02);
      whoosh(s, 200, 1500, 0.6, 0.3, t + 0.05);
      rumble(s, 0.7, 2, { freq: 120, delay: 0.15, dest: lowBus(s) });
    },
    magicmissile(s) {
      s.wet.gain.value = 0.5;
      const t = ctx.currentTime;
      [0, 0.18, 0.36].forEach((dt, i) => {
        const pan = (i - 1) * 0.6;
        tone(s, { freq: 700, to: 2600, type: "triangle", level: 0.06, attack: 0.01, dur: 0.15, pan, t: t + dt });
        burst(s, { type: "bandpass", freq: 1500, level: 0.4, dur: 0.06, pan, t: t + dt + 0.16 });
      });
    },
    viciousmockery(s) {
      s.wet.gain.value = 0.6;
      const t = ctx.currentTime;
      for (let i = 0; i < 5; i++) {
        tone(s, { freq: 520 - i * 40, to: 380 - i * 30, type: "sawtooth", level: 0.04, attack: 0.01, dur: 0.12, pan: rand(-0.7, 0.7), t: t + i * 0.16 });
      }
      whisper(s);
    },
    guidingbolt(s) {
      s.wet.gain.value = 0.7;
      const t = ctx.currentTime;
      whoosh(s, 500, 4000, 0.4, 0.2);
      [784, 988, 1175, 1568].forEach(freq => tone(s, { freq, level: 0.04, attack: 0.15, dur: 1.6, pan: rand(-0.4, 0.4), t: t + 0.35 }));
      burst(s, { type: "lowpass", freq: 600, level: 0.5, dur: 0.3, pan: 0, t: t + 0.35 });
    },
    chilltouch(s) {
      s.wet.gain.value = 0.8;
      const t = ctx.currentTime;
      tone(s, { freq: 220, to: 196, level: 0.05, attack: 0.3, dur: 1.8, t });
      tone(s, { freq: 233, to: 207, level: 0.035, attack: 0.3, dur: 1.8, t });
      whoosh(s, 1800, 500, 1.5, 0.12);
      whisper(s);
    },
  };

  const clockTick = (s, tock) => {
    burst(s, { type: "bandpass", freq: tock ? 2200 : 3200, level: 0.25, dur: 0.012, pan: 0 });
    tone(s, { freq: tock ? 900 : 1200, level: 0.03, attack: 0.001, dur: 0.04 });
  };

  function countdownFinale(s) {
    const t = ctx.currentTime;
    crack(s, t, 1);
    boom(s, t + 0.05);
    rumble(s, 0.8, 4, { freq: 150, delay: 0.2, dest: lowBus(s) });
  }

  // Layers

  /** A fresh layer with its own fade and reverb send, holding the nodes and timers that stop with it. */
  function open() {
    init();
    const fade = ctx.createGain(), wet = ctx.createGain();
    wet.gain.value = 0.25;
    fade.connect(master);
    fade.connect(wet).connect(reverb);
    return { fade, wet, nodes: [], timers: [] };
  }

  function close(s, fadeSeconds) {
    const t = ctx.currentTime;
    s.fade.gain.cancelScheduledValues(t);
    s.fade.gain.setValueAtTime(s.fade.gain.value, t);
    s.fade.gain.linearRampToValueAtTime(0, t + fadeSeconds);
    setTimeout(() => {
      s.timers.forEach(id => { clearTimeout(id); clearInterval(id); });
      s.nodes.forEach(n => n.stop());
      s.fade.disconnect();
    }, fadeSeconds * 1000 + 100);
  }

  // Public API

  function stop(fadeSeconds = 1.5) {
    if (!current) return;
    close(current, fadeSeconds);
    current = null;
  }

  function play(id) {
    if (!SCAPES[id]) return stop();
    if (current?.id === id) return;
    stop();
    current = Object.assign(open(), { id });
    current.fade.gain.setValueAtTime(0, ctx.currentTime);
    current.fade.gain.linearRampToValueAtTime(1, ctx.currentTime + 2);
    SCAPES[id](current);
  }

  function moment(name) {
    if (!MOMENTS[name]) return;
    const s = open();
    MOMENTS[name](s);
    setTimeout(() => close(s, 0.5), 4000);
  }

  /** Ticks until zero, twice as fast in the last ten seconds, then bursts. Zero seconds cancels. */
  function startCountdown(seconds) {
    if (countdown) close(countdown, 0.3);
    countdown = null;
    if (!seconds) return;
    const s = countdown = open(), end = performance.now() + seconds * 1000;
    drone(s, [55, 58.3], { type: "sawtooth", level: 0.012, cutoff: 260 });
    s.fade.gain.setValueAtTime(0.4, ctx.currentTime);
    s.fade.gain.linearRampToValueAtTime(1, ctx.currentTime + seconds);
    let tock = false;
    const tick = () => {
      const left = (end - performance.now()) / 1000;
      if (left <= 0.05) {
        countdownFinale(s);
        countdown = null;
        return s.timers.push(setTimeout(() => close(s, 1), 4000));
      }
      clockTick(s, tock = !tock);
      s.timers.push(setTimeout(tick, Math.min(left <= 10 ? 500 : 1000, left * 1000)));
    };
    tick();
  }

  function cue(name, value) {
    current?.cues?.[name]?.(value);
  }

  function applyGain() {
    if (master) master.gain.setTargetAtTime(muted ? 0 : volume, ctx.currentTime, 0.08);
  }

  function setVolume(v) { volume = v; applyGain(); }

  /** Muting silences the output but keeps the soundscape running, so unmuting resumes it in place. */
  function setMuted(m) { muted = m; applyGain(); }

  return { play, stop, cue, moment, countdown: startCountdown, setVolume, setMuted, get current() { return current?.id ?? null; } };
})();
