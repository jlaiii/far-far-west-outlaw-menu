(() => {
  'use strict';
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

  /* ---------- scroll progress + back-to-top (rAF-throttled) ---------- */
  const progress = $('#scrollProgress');
  const toTop = $('#toTop');
  let scrollQueued = false;
  const applyScroll = () => {
    scrollQueued = false;
    const doc = document.documentElement;
    const max = doc.scrollHeight - window.innerHeight;
    const pct = max > 0 ? (window.scrollY / max) * 100 : 0;
    if (progress) progress.style.width = pct.toFixed(2) + '%';
    if (toTop) toTop.classList.toggle('show', window.scrollY > 560);
  };
  const onScroll = () => {
    if (scrollQueued) return;
    scrollQueued = true;
    requestAnimationFrame(applyScroll);
  };
  window.addEventListener('scroll', onScroll, { passive: true });
  applyScroll();
  if (toTop) toTop.addEventListener('click', () => window.scrollTo({ top: 0, behavior: reduceMotion ? 'auto' : 'smooth' }));

  /* ---------- reveal on scroll ---------- */
  const revealEls = $$('.reveal');
  revealEls.forEach((el, i) => {
    el.style.setProperty('--d', Math.min(i % 6, 5) * 0.06 + 's');
  });
  if ('IntersectionObserver' in window && !reduceMotion) {
    const io = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (e.isIntersecting) {
          e.target.classList.add('in');
          io.unobserve(e.target);
        }
      }
    }, { threshold: 0.1, rootMargin: '0px 0px -30px 0px' });
    revealEls.forEach((el) => io.observe(el));
  } else {
    revealEls.forEach((el) => el.classList.add('in'));
  }

  /* ---------- animated counters ---------- */
  const animateCount = (el) => {
    const to = Number(el.dataset.to || 0);
    const suffix = el.dataset.suffix || '';
    if (reduceMotion) { el.textContent = to + suffix; return; }
    const dur = 1200;
    const start = performance.now();
    const tick = (now) => {
      const t = Math.min(1, (now - start) / dur);
      const eased = 1 - Math.pow(1 - t, 3);
      el.textContent = Math.round(to * eased) + suffix;
      if (t < 1) requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  };
  const counts = $$('.count');
  if ('IntersectionObserver' in window) {
    const cio = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (e.isIntersecting) { animateCount(e.target); cio.unobserve(e.target); }
      }
    }, { threshold: 0.6 });
    counts.forEach((el) => cio.observe(el));
  } else {
    counts.forEach(animateCount);
  }

  /* ---------- hero particles (few, transform/opacity only) ---------- */
  const particleBox = $('#particles');
  if (particleBox && !reduceMotion) {
    const colors = ['#e2b969', '#f4d79a', '#7be3d4', '#b48b49'];
    const frag = document.createDocumentFragment();
    for (let i = 0; i < 12; i++) {
      const p = document.createElement('i');
      p.style.left = Math.random() * 100 + '%';
      p.style.top = 55 + Math.random() * 45 + '%';
      p.style.background = colors[i % colors.length];
      p.style.animationDuration = 7 + Math.random() * 8 + 's';
      p.style.animationDelay = -Math.random() * 10 + 's';
      p.style.opacity = (0.25 + Math.random() * 0.4).toFixed(2);
      const size = 2 + Math.random() * 3;
      p.style.width = size + 'px';
      p.style.height = size + 'px';
      frag.appendChild(p);
    }
    particleBox.appendChild(frag);
  }

  /* ---------- nav ---------- */
  const navToggle = $('#navToggle');
  const navLinks = $('#navLinks');
  if (navToggle && navLinks) {
    navToggle.addEventListener('click', () => {
      const open = navLinks.classList.toggle('open');
      navToggle.setAttribute('aria-expanded', String(open));
    });
    $$('a', navLinks).forEach((a) => a.addEventListener('click', () => {
      navLinks.classList.remove('open');
      navToggle.setAttribute('aria-expanded', 'false');
    }));
  }
  const sectionIds = ['features', 'showcase', 'install', 'about'];
  const navAnchors = $$('.nav-links a[href^="#"]');
  if ('IntersectionObserver' in window && navAnchors.length) {
    const setActive = (id) => navAnchors.forEach((a) => a.classList.toggle('active', a.getAttribute('href') === '#' + id));
    const sio = new IntersectionObserver((entries) => {
      for (const e of entries) {
        if (e.isIntersecting) setActive(e.target.id);
      }
    }, { rootMargin: '-40% 0px -50% 0px' });
    sectionIds.forEach((id) => {
      const s = document.getElementById(id);
      if (s) sio.observe(s);
    });
  }

  /* ---------- hero tilt (rAF-throttled) ---------- */
  const tilt = $('#tiltCard');
  if (tilt && !reduceMotion && window.matchMedia('(pointer: fine)').matches) {
    const strength = 6;
    let mx = 0, my = 0, tiltQueued = false;
    const applyTilt = () => {
      tiltQueued = false;
      const r = tilt.getBoundingClientRect();
      const x = (mx - r.left) / r.width - 0.5;
      const y = (my - r.top) / r.height - 0.5;
      tilt.style.transform = `perspective(1100px) rotateY(${(x * strength).toFixed(2)}deg) rotateX(${(-y * strength).toFixed(2)}deg)`;
    };
    tilt.addEventListener('mousemove', (ev) => {
      mx = ev.clientX; my = ev.clientY;
      if (tiltQueued) return;
      tiltQueued = true;
      requestAnimationFrame(applyTilt);
    });
    tilt.addEventListener('mouseleave', () => { tilt.style.transform = ''; });
  }

  /* ---------- card spotlight (rAF-throttled) ---------- */
  $$('.card').forEach((card) => {
    let mx = 0, my = 0, queued = false;
    const apply = () => {
      queued = false;
      const r = card.getBoundingClientRect();
      card.style.setProperty('--mx', ((mx - r.left) / r.width) * 100 + '%');
      card.style.setProperty('--my', ((my - r.top) / r.height) * 100 + '%');
    };
    card.addEventListener('mousemove', (ev) => {
      mx = ev.clientX; my = ev.clientY;
      if (queued) return;
      queued = true;
      requestAnimationFrame(apply);
    });
  });

  /* ---------- showcase gallery (loads images on demand) ---------- */
  const shots = $$('#shots .shot');
  const thumbs = $$('#shotThumbs .thumb');
  const shotProgress = $('#shotProgress');
  let shotIndex = 0;
  let shotTimer = null;
  const SHOT_MS = 4800;

  const ensureShot = (index) => {
    const shot = shots[(index + shots.length) % shots.length];
    if (!shot) return;
    const img = shot.querySelector('img');
    if (img && !img.getAttribute('src') && img.dataset.src) img.src = img.dataset.src;
  };

  const showShot = (index) => {
    if (!shots.length) return;
    shotIndex = (index + shots.length) % shots.length;
    ensureShot(shotIndex);
    ensureShot(shotIndex + 1);
    shots.forEach((s, i) => s.classList.toggle('is-active', i === shotIndex));
    thumbs.forEach((t, i) => t.classList.toggle('is-active', i === shotIndex));
    restartShots();
  };

  const restartShots = () => {
    clearInterval(shotTimer);
    if (shotProgress) shotProgress.style.width = '0%';
    if (reduceMotion) return;
    const start = performance.now();
    shotTimer = setInterval(() => {
      if (document.hidden) return;
      const t = Math.min(1, (performance.now() - start) / SHOT_MS);
      if (shotProgress) shotProgress.style.width = (t * 100).toFixed(1) + '%';
      if (t >= 1) showShot(shotIndex + 1);
    }, 120);
  };

  thumbs.forEach((t, i) => t.addEventListener('click', () => showShot(i)));
  const stage = $('.showcase-stage');
  if (stage) {
    stage.addEventListener('mouseenter', () => clearInterval(shotTimer));
    stage.addEventListener('mouseleave', restartShots);
  }
  if (shots.length) {
    ensureShot(1);
    restartShots();
  }
})();
