// Procedural soundscapes for the scenes, synthesized live with Web Audio (no audio files).
// Sound.play(id) crossfades to a soundscape, Sound.thunder(n) is triggered by the lamp's lightning flashes.

const Sound = (() => {
  let ctx, master, reverb;
  let current = null;           // { id, fade, nodes, timers }
  let volume = 0.6;
  let muted = false;

  const rand = (a, b) => a + Math.random() * (b - a);
  const pick = list => list[Math.floor(Math.random() * list.length)];

  function init() {
    if (!ctx) {
      ctx = new AudioContext();
      master = ctx.createGain();
      master.gain.value = muted ? 0 : volume;
      master.connect(ctx.destination);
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

  function burst(s, { color = "white", type = "highpass", freq = 2000, level = 0.2, dur = 0.02, pan = rand(-0.6, 0.6), t = ctx.currentTime }) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    src.buffer = noise(color);
    Object.assign(f, { type });
    f.frequency.value = freq;
    envelope(g.gain, t, level, 0.002, dur);
    src.connect(f).connect(g).connect(out(s, pan));
    src.start(t, rand(0, 6), dur + 0.05);
  }

  function tone(s, { freq, to = freq, type = "sine", level = 0.1, attack = 0.005, dur = 0.2, pan = 0, t = ctx.currentTime }) {
    const osc = ctx.createOscillator(), g = ctx.createGain();
    Object.assign(osc, { type });
    osc.frequency.setValueAtTime(freq, t);
    if (to !== freq) osc.frequency.exponentialRampToValueAtTime(to, t + attack + dur);
    envelope(g.gain, t, level, attack, dur);
    osc.connect(g).connect(out(s, pan));
    osc.start(t);
    osc.stop(t + attack + dur + 0.05);
  }

  // Sound events

  const crackle = (s, level) => burst(s, { freq: rand(1500, 5000), level: level * rand(0.3, 1), dur: rand(0.004, 0.03) });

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

  function bubbles(s, low = 300, high = 900, level = 0.06) {
    let t = ctx.currentTime;
    for (let i = 0, n = Math.floor(rand(1, 5)); i < n; i++) {
      tone(s, { freq: rand(low, low * 1.5), to: rand(high * 0.7, high), level, dur: rand(0.04, 0.1), pan: rand(-0.5, 0.5), t });
      t += rand(0.05, 0.25);
    }
  }

  const PENTATONIC = [1047, 1175, 1319, 1568, 1760, 2093, 2349];
  const chime = s => tone(s, { freq: pick(PENTATONIC), level: 0.035, attack: 0.01, dur: rand(1.5, 3), pan: rand(-0.8, 0.8) });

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

  function rumble(s, level, seconds) {
    const src = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain(), t = ctx.currentTime;
    src.buffer = noise("brown");
    f.type = "lowpass";
    f.frequency.value = rand(140, 240);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(level, t + 0.25);
    for (let x = 0.4; x < seconds; x += 0.25) g.gain.linearRampToValueAtTime(level * rand(0.4, 1) * (1 - x / seconds), t + x);
    g.gain.linearRampToValueAtTime(0, t + seconds);
    src.connect(f).connect(g).connect(out(s));
    src.start(t, rand(0, 4), seconds + 0.1);
  }

  function thunderIn(s, flashes) {
    let t = ctx.currentTime + 0.03;
    for (let i = 0; i < flashes; i++) {
      burst(s, { type: "lowpass", freq: rand(3000, 6000), level: 0.9, dur: rand(0.25, 0.5), pan: rand(-0.4, 0.4), t });
      t += rand(0.12, 0.3);
    }
    rumble(s, 1.2, rand(4, 7));
  }

  // Soundscapes, keyed by scene id

  const SCAPES = {
    taverne(s) {
      [350, 600, 950, 1400].forEach(freq => {
        const layer = bed(s, "pink", { type: "bandpass", freq, Q: 3 }, 0.12);
        lfo(s, layer.gain.gain, rand(0.3, 1.1), 0.07);
      });
      every(s, 1500, 6000, () => clink(s));
      every(s, 200, 1200, () => crackle(s, 0.12));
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
      bed(s, "pink", { type: "highpass", freq: 700 }, 0.28);
      const wind = bed(s, "pink", { type: "bandpass", freq: 400 }, 0.09);
      lfo(s, wind.gain.gain, 0.08, 0.06);
      // Without the Mac app nothing reports flashes, so thunder rolls on its own
      if (!window.webkit?.messageHandlers?.lamp) every(s, 8000, 20000, () => thunderIn(s, Math.ceil(rand(0, 3))));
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

  // Public API

  function stop(fadeSeconds = 1.5) {
    if (!current) return;
    const s = current, t = ctx.currentTime;
    current = null;
    s.fade.gain.cancelScheduledValues(t);
    s.fade.gain.setValueAtTime(s.fade.gain.value, t);
    s.fade.gain.linearRampToValueAtTime(0, t + fadeSeconds);
    setTimeout(() => {
      s.timers.forEach(id => { clearTimeout(id); clearInterval(id); });
      s.nodes.forEach(n => n.stop());
      s.fade.disconnect();
    }, fadeSeconds * 1000 + 100);
  }

  function play(id) {
    if (!SCAPES[id]) return stop();
    init();
    if (current?.id === id) return;
    stop();
    const fade = ctx.createGain(), wet = ctx.createGain();
    fade.gain.setValueAtTime(0, ctx.currentTime);
    fade.gain.linearRampToValueAtTime(1, ctx.currentTime + 2);
    wet.gain.value = 0.25;
    fade.connect(master);
    fade.connect(wet).connect(reverb);
    current = { id, fade, wet, nodes: [], timers: [] };
    SCAPES[id](current);
  }

  function thunder(flashes) {
    if (current?.id === "gewitter") thunderIn(current, flashes);
  }

  function applyGain() {
    if (master) master.gain.setTargetAtTime(muted ? 0 : volume, ctx.currentTime, 0.08);
  }

  function setVolume(v) { volume = v; applyGain(); }

  /** Muting silences the output but keeps the soundscape running, so unmuting resumes it in place. */
  function setMuted(m) { muted = m; applyGain(); }

  return { play, stop, thunder, setVolume, setMuted, get current() { return current?.id ?? null; } };
})();
