// A small playable taste of BabyTyper. Words, colors, pace and exits match the Mac app.
// Nothing typed here is stored or sent anywhere.
(() => {
  const letters = {
    A: ['🐊', 'Alligator'], B: ['🐻', 'Bear'], C: ['🐱', 'Cat'], D: ['🐶', 'Dog'], E: ['🐘', 'Elephant'], F: ['🐟', 'Fish'],
    G: ['🦒', 'Giraffe'], H: ['🦛', 'Hippo'], I: ['🦎', 'Iguana'], J: ['🪼', 'Jellyfish'], K: ['🐨', 'Koala'], L: ['🦁', 'Lion'],
    M: ['🐵', 'Monkey'], N: ['🪺', 'Nest'], O: ['🦉', 'Owl'], P: ['🐧', 'Penguin'], Q: ['👸', 'Queen'], R: ['🐰', 'Rabbit'],
    S: ['🐍', 'Snake'], T: ['🐯', 'Tiger'], U: ['🦄', 'Unicorn'], V: ['🌋', 'Volcano'], W: ['🐳', 'Whale'], X: ['🦊', 'Fox'],
    Y: ['🪀', 'Yo-yo'], Z: ['🦓', 'Zebra'],
  };
  const numbers = ['Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine'];
  const surprises = [
    ['🐸', 'Frog'], ['🦆', 'Duck'], ['🐮', 'Cow'], ['🐷', 'Pig'], ['🐔', 'Chicken'], ['🐴', 'Horse'], ['🐑', 'Sheep'], ['🐢', 'Turtle'],
    ['🦋', 'Butterfly'], ['🐝', 'Bee'], ['🐙', 'Octopus'], ['🦖', 'Dinosaur'], ['🚗', 'Car'], ['🚂', 'Train'], ['🚀', 'Rocket'],
    ['🎈', 'Balloon'], ['🌈', 'Rainbow'], ['🍎', 'Apple'], ['🍌', 'Banana'], ['⚽️', 'Ball'],
  ];
  const colors = ['#e3aba1', '#e8bf94', '#e3d4a1', '#b0cca6', '#9cc7c7', '#b0bade', '#c9b3d6'];
  const cardPause = 900, keyHold = 1000, mouseHold = 3000, exitShown = 8000;

  const $ = (id) => document.getElementById(id);
  const stage = $('stage'), field = $('field'), video = $('demo'), panel = $('panel');
  const corner = $('corner'), cornerText = $('corner-text'), exitButton = $('exit'), ring = $('ring'), sound = $('sound');
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const pick = (list) => list[Math.floor(Math.random() * list.length)];

  let playing = false, lastCard = 0, colorIndex = 0, bubbleTimer = 0;
  let cornerSince = 0, comboSince = 0, frame = 0, exitTimer = 0;

  function cardFor(key) {
    const letter = key.length === 1 ? key.toUpperCase() : '';
    if (letters[letter]) {
      const [picture, word] = letters[letter];
      const speech = letter === 'X' ? 'X is at the end of fox!' : `${letter === 'A' ? 'Letter A' : letter} is for ${word.toLowerCase()}!`;
      return { big: letter, picture, word, speech };
    }
    if (/^[0-9]$/.test(key)) {
      const n = Number(key);
      return { big: key, stars: '⭐️'.repeat(n), word: numbers[n], speech: n === 0 ? 'Zero!' : n === 1 ? 'One star!' : `${numbers[n]} stars!` };
    }
    const [picture, word] = pick(surprises), name = word.toLowerCase(), article = /^[aeiou]/.test(name) ? 'an' : 'a';
    return { picture, word, speech: pick([`Hello, ${name}!`, `Look, it's ${article} ${name}!`, `I see ${article} ${name}!`]) };
  }

  function make(className, text) {
    const node = document.createElement('div');
    node.className = className;
    if (text) node.textContent = text;
    return node;
  }

  function show(key) {
    const now = performance.now();
    if (now - lastCard < cardPause) return dots(Math.random() * field.clientWidth, Math.random() * field.clientHeight, 1);
    lastCard = now;
    const card = cardFor(key), node = make('card'), top = make('top');
    if (card.big) top.append(make('letter', card.big));
    if (card.picture) top.append(make('picture', card.picture));
    node.append(top);
    if (card.stars) node.append(make('stars', card.stars));
    node.append(make('word', card.word));
    node.style.color = colors[colorIndex++ % colors.length];
    field.append(node);
    place(node);
    node.addEventListener('animationend', () => node.remove());
    say(card.speech);
  }

  // A random spot below the exit message, away from the cards that can still be seen.
  function place(node) {
    const w = node.offsetWidth, h = node.offsetHeight, edge = field.clientHeight * 0.04;
    const top = corner.offsetTop + corner.offsetHeight + 4;
    const others = [...field.querySelectorAll('.card')].filter((c) => c !== node && getComputedStyle(c).opacity > 0.25);
    let best, bestRoom = -1;
    for (let i = 0; i < 14; i++) {
      const x = edge + Math.random() * Math.max(0, field.clientWidth - w - edge * 2);
      const y = top + Math.random() * Math.max(0, field.clientHeight - h - top - edge);
      const room = Math.min(1e6, ...others.map((c) => Math.hypot(c.offsetLeft + c.offsetWidth / 2 - x - w / 2, c.offsetTop + c.offsetHeight / 2 - y - h / 2)));
      if (room > bestRoom) { best = [x, y]; bestRoom = room; }
    }
    node.style.left = best[0] + 'px';
    node.style.top = best[1] + 'px';
  }

  function dots(x, y, count) {
    for (let i = 0; i < count && field.querySelectorAll('.dot').length < 30; i++) {
      const dot = make('dot'), angle = Math.random() * 2 * Math.PI, reach = 25 + Math.random() * 60;
      dot.style.cssText = `left:${x}px;top:${y}px;background:${pick(colors)};--dx:${Math.cos(angle) * reach}px;--dy:${Math.sin(angle) * reach}px`;
      dot.addEventListener('animationend', () => dot.remove());
      field.append(dot);
    }
  }

  function addBubble(anywhere) {
    if (field.querySelectorAll('.bubble').length >= 6) return;
    const bubble = make('bubble'), size = 7 + Math.random() * 8, seconds = 26 + Math.random() * 24;
    bubble.style.cssText = `width:${size}cqmin;height:${size}cqmin;left:${Math.random() * 90}%;--c:${pick(colors)};animation-duration:${seconds}s;animation-delay:${anywhere ? -Math.random() * seconds * 0.8 : 0}s`;
    bubble.addEventListener('animationend', () => bubble.remove());
    field.append(bubble);
  }

  function say(text) {
    if (!sound.checked || !('speechSynthesis' in window)) return;
    speechSynthesis.cancel();
    const words = new SpeechSynthesisUtterance(text);
    words.lang = 'en-US';
    words.rate = 0.95;
    speechSynthesis.speak(words);
  }

  // Both exits fill a ring, as in the app.
  function tick() {
    const now = performance.now();
    const held = cornerSince ? (now - cornerSince) / mouseHold : comboSince ? (now - comboSince) / keyHold : 0;
    ring.style.setProperty('--p', Math.min(1, held));
    if (cornerSince && held >= 1) offerExit();
    cornerText.textContent = held > 0 ? (comboSince && held >= 1 ? 'Now let go' : 'Keep holding…') : 'Grown-ups: hold mouse button here to exit';
    frame = cornerSince || comboSince ? requestAnimationFrame(tick) : 0;
  }
  const startTick = () => { if (!frame) frame = requestAnimationFrame(tick); };

  function offerExit() {
    cornerSince = 0;
    exitButton.hidden = false;
    cornerText.hidden = true;
    clearTimeout(exitTimer);
    exitTimer = setTimeout(hideExit, exitShown);
  }
  function hideExit() {
    exitButton.hidden = true;
    cornerText.hidden = false;
  }

  function start() {
    if (playing) return;
    playing = true;
    video.pause();
    video.hidden = true;
    stage.hidden = panel.hidden = false;
    hideExit();
    lastCard = 0;
    if (!calm) {
      for (let i = 0; i < 6; i++) addBubble(true);
      bubbleTimer = setInterval(addBubble, 4000);
    }
    stage.focus({ preventScroll: true });
    stage.scrollIntoView({ behavior: calm ? 'auto' : 'smooth', block: 'center' });
    show('H');
  }

  function stop() {
    if (!playing) return;
    playing = false;
    cornerSince = comboSince = 0;
    clearInterval(bubbleTimer);
    clearTimeout(exitTimer);
    if ('speechSynthesis' in window) speechSynthesis.cancel();
    if (document.fullscreenElement) document.exitFullscreen();
    field.replaceChildren();
    stage.hidden = panel.hidden = true;
    video.hidden = false;
    if (!calm) video.play().catch(() => {});
    $('try').focus({ preventScroll: true });
  }

  stage.addEventListener('keydown', (e) => {
    if (e.target !== stage || e.key === 'Tab') return; // Tab still moves on, so nobody is trapped here
    if (e.code === 'KeyE' && e.ctrlKey && e.shiftKey) {
      e.preventDefault();
      if (!comboSince) comboSince = performance.now();
      return startTick();
    }
    // Leave the browser's own shortcuts alone.
    if ((e.metaKey || e.ctrlKey || e.altKey) && !['Meta', 'Control', 'Alt', 'Shift'].includes(e.key)) return;
    e.preventDefault();
    comboSince = 0;
    if (!e.repeat) show(e.key);
  });
  stage.addEventListener('keyup', (e) => {
    if (!comboSince || !(e.code === 'KeyE' || e.key === 'Control' || e.key === 'Shift')) return;
    const done = performance.now() - comboSince >= keyHold;
    comboSince = 0;
    if (done) stop();
  });
  stage.addEventListener('blur', () => { comboSince = 0; });

  field.addEventListener('pointerdown', (e) => {
    const box = field.getBoundingClientRect(), x = e.clientX - box.left, y = e.clientY - box.top;
    dots(x, y, 4);
    if (e.target.classList.contains('bubble')) e.target.remove();
    else if (e.pointerType !== 'mouse') show(pick(Object.keys(letters))); // no keyboard on a phone, so taps bring letters
  });
  let lastDot = [0, 0];
  field.addEventListener('pointermove', (e) => {
    const box = field.getBoundingClientRect(), x = e.clientX - box.left, y = e.clientY - box.top;
    if (Math.hypot(x - lastDot[0], y - lastDot[1]) < 40) return;
    lastDot = [x, y];
    dots(x, y, 1);
  });
  stage.addEventListener('pointerdown', (e) => {
    if (e.target.closest('button')) return;
    e.preventDefault();
    stage.focus({ preventScroll: true });
  });
  corner.addEventListener('pointerdown', () => { cornerSince = performance.now(); startTick(); });
  for (const type of ['pointerup', 'pointercancel', 'pointerleave']) corner.addEventListener(type, () => { cornerSince = 0; });
  stage.addEventListener('contextmenu', (e) => e.preventDefault());

  exitButton.addEventListener('click', stop);
  $('stop').addEventListener('click', stop);
  $('try').addEventListener('click', start);
  sound.addEventListener('change', () => { if (!sound.checked && 'speechSynthesis' in window) speechSynthesis.cancel(); stage.focus(); });
  const full = $('full');
  if (stage.requestFullscreen) full.addEventListener('click', () => stage.requestFullscreen().then(() => stage.focus()).catch(() => {}));
  else full.hidden = true;
})();
