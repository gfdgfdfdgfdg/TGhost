(() => {
  'use strict';

  function starfield(canvas) {
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const reduced = matchMedia('(prefers-reduced-motion: reduce)');
    const coarse = matchMedia('(pointer: coarse)');
    const tau = Math.PI * 2;
    const stars = [];
    let width, height, density;
    let visible = true, frame = 0, last = 0, t = 0;
    let x = 0, y = 0, targetX = 0, targetY = 0;
    let streak, nextStreak = 3.8;

    // Bake the light falloff once, including a very faint diffraction cross.
    function sprite(flare) {
      const tile = document.createElement('canvas');
      tile.width = tile.height = 64;
      const pen = tile.getContext('2d');
      const light = pen.createRadialGradient(32, 32, 0, 32, 32, 32);
      light.addColorStop(0, '#fff');
      light.addColorStop(.14, '#eaf7ff');
      light.addColorStop(.25, '#9ed3ffa1');
      light.addColorStop(.44, '#4fa6ff3d');
      light.addColorStop(1, '#4586ff00');
      pen.fillStyle = light;
      pen.fillRect(0, 0, 64, 64);
      if (flare) {
        pen.translate(32, 32);
        pen.fillStyle = '#d7efff85';
        for (let i = 0; i < 4; i++) {
          pen.beginPath();
          pen.moveTo(-2, 0);
          pen.lineTo(0, 32);
          pen.lineTo(2, 0);
          pen.fill();
          pen.rotate(Math.PI / 2);
        }
      }
      return tile;
    }
    const point = sprite(false), flare = sprite(true);

    function drawStreak() {
      if (t >= nextStreak) {
        const side = Math.random() > .5 ? 1 : -1;
        streak = {
          x: width * (side === 1 ? .035 : .965),
          y: height * (.15 + Math.random() * .23),
          length: side * Math.min(width * .32, 390),
          start: t
        };
        nextStreak = t + 9 + Math.random() * 10;
      }
      if (!streak) return;
      const u = (t - streak.start) / 1.16;
      if (u >= 1) { streak = null; return; }
      const dx = streak.length * u;
      const dy = Math.abs(dx) * .44;
      const sx = streak.x + dx, sy = streak.y + dy;
      const tail = Math.min(u, .55) * streak.length;
      const tx = sx - tail, ty = sy - Math.abs(tail) * .44;
      const trail = ctx.createLinearGradient(tx, ty, sx, sy);
      trail.addColorStop(0, '#5599ff00');
      trail.addColorStop(.7, '#80bfff66');
      trail.addColorStop(1, '#ecfaff');
      ctx.globalAlpha = .8 * Math.sin(Math.PI * u) ** 2;
      ctx.strokeStyle = trail;
      ctx.lineWidth = .95;
      ctx.beginPath();
      ctx.moveTo(tx, ty);
      ctx.lineTo(sx, sy);
      ctx.stroke();
      ctx.drawImage(point, sx - 5, sy - 5, 10, 10);
    }

    function draw() {
      ctx.clearRect(0, 0, width, height);
      for (const star of stars) {
        const phase = star.phase + t * star.frequency;
        const z = star.z + .025 * Math.sin(.19 * t + star.phase);
        const scale = star.z / z;
        const sx = width / 2 + star.x * (width + 48) * scale + (x * 20 + 6 * Math.sin(phase * .27)) / z;
        const sy = height / 2 + star.y * (height + 48) * scale + (y * 14 + 10 * Math.cos(phase * .21)) / z;
        if (sx < -8 || sx > width + 8 || sy < -8 || sy > height + 8) continue;
        const edge = Math.max(Math.abs(sx / width - .5), Math.abs(sy / height - .5) * .8);
        const mask = Math.min(1, Math.max(0, (edge - .15) * 7));
        const blink = .5 + .5 * Math.sin(phase);
        ctx.globalAlpha = star.opacity * mask * (.44 + .56 * blink);
        const size = star.size / z * (.85 + .25 * blink);
        ctx.drawImage(star.image, sx - size / 2, sy - size / 2, size, size);
      }
      if (!reduced.matches) drawStreak();
      ctx.globalAlpha = 1;
    }

    function animate(now) {
      frame = requestAnimationFrame(animate);
      if (now - last < (coarse.matches ? 31 : 15)) return;
      const dt = last ? Math.min((now - last) / 1000, .08) : 0;
      last = now;
      t += dt;
      const ease = 1 - Math.exp(-dt * 3);
      x += (targetX - x) * ease;
      y += (targetY - y) * ease;
      draw();
    }

    function sync() {
      cancelAnimationFrame(frame);
      frame = last = 0;
      if (!visible || document.hidden || !width || !height) return;
      if (reduced.matches) {
        x = y = targetX = targetY = 0;
        draw();
      } else {
        frame = requestAnimationFrame(animate);
      }
    }

    function resize() {
      width = canvas.clientWidth;
      height = canvas.clientHeight;
      if (!width || !height) { sync(); return; }
      const area = width * height;
      density = Math.min(window.devicePixelRatio || 1, 2, Math.sqrt(3200000 / area));
      canvas.width = Math.round(width * density);
      canvas.height = Math.round(height * density);
      ctx.setTransform(density, 0, 0, density, 0, 0);

      // Preserve the constellation when mobile browser controls resize the viewport.
      const count = Math.min(270, Math.max(58, Math.round(area / 6400)));
      if (stars.length > count) stars.length = count;
      for (let i = stars.length; i < count; i++) {
        const z = .72 + Math.random() * 1.36;
        const bright = Math.random() < .055;
        stars.push({
          z,
          x: Math.random() - .5,
          y: Math.random() - .5,
          frequency: .56 + Math.random() * 1.6,
          phase: Math.random() * tau,
          opacity: bright ? .93 : .34 + Math.random() * .44,
          size: bright ? 12 : 3.4 + Math.random() * 4.3,
          image: bright ? flare : point
        });
      }
      sync();
    }

    window.addEventListener('pointermove', e => {
      if (!visible || reduced.matches || e.pointerType === 'touch') return;
      targetX = 1 - 2 * e.clientX / window.innerWidth;
      targetY = 1 - 2 * e.clientY / window.innerHeight;
    }, { passive: true });
    document.documentElement.addEventListener('pointerleave', () => { targetX = targetY = 0; });
    document.addEventListener('visibilitychange', sync);
    if (reduced.addEventListener) reduced.addEventListener('change', sync);
    else reduced.addListener(sync);
    if (window.IntersectionObserver) {
      new IntersectionObserver(([entry]) => { visible = entry.isIntersecting; sync(); }).observe(canvas);
    }
    if (window.ResizeObserver) new ResizeObserver(resize).observe(canvas);
    else window.addEventListener('resize', resize);
    resize();
  }

  function soundscape(button) {
    const Audio = window.AudioContext || window.webkitAudioContext;
    let audio, master, timer, enabled = false;

    function display() {
      button.setAttribute('aria-pressed', String(enabled));
      button.setAttribute('aria-label', enabled ? 'Выключить звук' : 'Включить звук');
    }

    function unavailable() {
      enabled = false;
      display();
      button.disabled = true;
      button.setAttribute('aria-label', 'Звук недоступен');
      if (audio && audio.state !== 'closed') audio.close().catch(() => {});
    }

    // A slowly breathing Dadd9 chord. Slightly detuned pairs beat independently.
    function createPad() {
      audio = new Audio();
      master = audio.createGain();
      master.gain.value = 0;
      master.connect(audio.destination);
      const voices = [
        [73.416, .106, .037, 0], [110, .047, .054, -.18],
        [146.63, .042, .073, -.48], [147.04, .042, .065, .48],
        [185, .031, .045, .23], [220.14, .022, .059, -.32],
        [329.63, .011, .033, .52], [440.21, .006, .081, -.63]
      ];
      for (const [hz, volume, speed, pan] of voices) {
        const tone = audio.createOscillator(), swell = audio.createOscillator();
        const level = audio.createGain(), depth = audio.createGain();
        tone.frequency.value = hz;
        swell.frequency.value = speed;
        level.gain.value = volume * .6;
        depth.gain.value = volume * .4;
        swell.connect(depth);
        depth.connect(level.gain);
        tone.connect(level);
        if (audio.createStereoPanner) {
          const stereo = audio.createStereoPanner();
          stereo.pan.value = pan;
          level.connect(stereo);
          stereo.connect(master);
        } else level.connect(master);
        tone.start();
        swell.start();
      }
    }

    function update() {
      clearTimeout(timer);
      if (!audio || audio.state === 'closed') return;
      const play = enabled && !document.hidden;
      const now = audio.currentTime;
      master.gain.cancelScheduledValues(now);
      master.gain.setTargetAtTime(play ? .55 : 0, now, play ? .65 : .055);
      if (play) {
        audio.resume().catch(() => { if (enabled && !document.hidden) unavailable(); });
      } else if (document.hidden) {
        audio.suspend().catch(() => {});
      } else {
        timer = setTimeout(() => {
          if (!enabled && audio.state === 'running') audio.suspend().catch(() => {});
        }, 400);
      }
    }

    if (!Audio) return unavailable();
    display();
    button.addEventListener('click', () => {
      try {
        if (!audio) createPad();
        enabled = !enabled;
        display();
        update();
      } catch {
        unavailable();
      }
    });
    document.addEventListener('visibilitychange', update);
  }

  function init() {
    const canvas = document.getElementById('atmosphere');
    const sound = document.getElementById('sound');
    if (sound) soundscape(sound);
    if (canvas) starfield(canvas);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init, { once: true });
  else init();
})();
