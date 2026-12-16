"use strict";

// A single timeline drives both copies of the desktop. No audio or device APIs.
const tour = document.querySelector("#tour");
const phone = tour.querySelector(".desktop");
const mac = phone.cloneNode(true);
tour.querySelector(".lid").append(mac);
const copies = [mac, phone].map(screen => {
  const memo = document.createElement("div");
  memo.className = "memo";
  memo.innerHTML = "<b>Notes</b><div></div>";
  const ripple = document.createElement("div");
  ripple.className = "ripple";
  screen.append(memo, ripple);
  return { memo, line: memo.lastElementChild, ripple, status: screen.querySelector(".skydive-bar span"),
    app: screen.querySelector(".menubar b") };
});
const labels = [
  "Skydive runs in ChatGPT on the Mac. SkyDrive streams the screen to your phone.",
  "Tap Unmute on your phone, then start listening in Skydive.",
  "Skydive opens Notes and writes a packing list while you watch."
];
const chapters = [...tour.querySelectorAll("[data-chapter]")];
const caption = tour.querySelector("#caption");
const speech = tour.querySelector(".words");
const playback = tour.querySelector("#playback");
const motion = matchMedia("(prefers-reduced-motion: reduce)");
const phrase = "Make a packing list in Notes.";
const starts = [0, 3500, 6700, 14500];
let elapsed = 0;
let running = !motion.matches;
let inView = true;
let previousStep = -1;
let previousTime = 0;
let frame = 0;
let lastPaint = 0;
function renderTour() {
  const step = elapsed < starts[1] ? 0 : elapsed < starts[2] ? 1 : 2;
  const time = elapsed - starts[step];
  const voice = step === 2;
  if (step !== previousStep) {
    tour.dataset.step = String(step);
    caption.textContent = labels[step];
    tour.querySelector(".return span").textContent = step === 1 ? "Tap" : "Voice";
    chapters.forEach((chapter, index) => chapter.setAttribute("aria-pressed", String(step === index)));
    setMicrophone(heroMic, voice);
    heroMic.setAttribute("aria-label", voice ? "Mic live in simulation. Mute example." : "Mic off in simulation. Show voice example.");
    heroMic.title = voice ? "Return to screen streaming" : "Show the voice example";
    previousStep = step;
  }
  const tap = step === 1 && time >= 1050 && time < 1850;
  const opening = voice && time >= 2450;
  const open = voice && time >= 3600;
  const position = step === 0 ? (time < 1600 ? [27,48] : [54,59]) :
    open ? [75,64] : opening ? [57,91] : [70,21];
  tour.style.setProperty("--px", position[0] + "%");
  tour.style.setProperty("--py", position[1] + "%");
  tour.style.setProperty("--progress", (100 * time / (starts[step + 1] - starts[step])) + "%");
  const spoken = voice ? phrase.slice(0, Math.max(4, Math.floor(time / 80))) : "";
  const text = open ? packingList.slice(0, Math.max(0, Math.floor((time - 3750) / 74))) : "";
  const status = open ? (text === packingList ? "Done" : "Typing…") : opening ? "Opening…" :
    voice || (step === 1 && time >= 1300) ? "Listening" : "Running";
  if (speech.textContent !== spoken) speech.textContent = spoken;
  for (const copy of copies) {
    copy.memo.hidden = !open;
    copy.ripple.hidden = !(tap || (opening && !open && time > 3300));
    if (copy.status.textContent !== status) copy.status.textContent = status;
    const app = open ? "Notes" : "Finder";
    if (copy.app.textContent !== app) copy.app.textContent = app;
    if (copy.line.textContent !== text) copy.line.textContent = text;
  }
}
function advance(now) {
  if (previousTime) elapsed = (elapsed + Math.min(now - previousTime, 250)) % starts[3];
  previousTime = now;
  if (now - lastPaint >= 50) {
    renderTour();
    lastPaint = now;
  }
  frame = requestAnimationFrame(advance);
}
function syncPlayback() {
  cancelAnimationFrame(frame);
  previousTime = 0;
  const play = running && inView && !document.hidden && !demo.open && !macGuide.open;
  tour.classList.toggle("still", !play);
  playback.setAttribute("aria-label", running ? "Pause walkthrough" : "Play walkthrough");
  playback.querySelector("use").setAttribute("href", running ? "#pause" : "#resume");
  renderTour();
  if (play) frame = requestAnimationFrame(advance);
}
function selectChapter(index) {
  elapsed = starts[index] + (running ? 0 : [0,2200,6700][index]);
  syncPlayback();
}
chapters.forEach((button, index) => button.addEventListener("click", () => selectChapter(index)));
heroMic.addEventListener("click", () => selectChapter(pressed(heroMic) ? 0 : 2));
playback.addEventListener("click", () => {
  running = !running;
  syncPlayback();
});
tour.querySelector("#restart").addEventListener("click", () => {
  running = true;
  selectChapter(0);
});
motion.addEventListener("change", () => {
  running = !motion.matches;
  syncPlayback();
});
document.addEventListener("visibilitychange", syncPlayback);
const dialogObserver = new MutationObserver(syncPlayback);
for (const dialog of [demo, macGuide]) {
  dialogObserver.observe(dialog, { attributes: true, attributeFilter: ["open"] });
}
new IntersectionObserver(entries => {
  inView = entries[0].isIntersecting;
  syncPlayback();
}).observe(tour);
syncPlayback();

// Install the demo only. Native screen sharing requires a separate Mac host.
const installNow = document.querySelector("#install-now");
const installResult = document.querySelector("#install-result");
const instructions = document.querySelector("#how-install");
const platforms = document.querySelectorAll("[data-os]");
const guides = {
  ios: instructions.textContent,
  android: "Open this page in Chrome. Tap the ⋮ menu, then Add to Home screen. Choose Install if offered, or create a shortcut.",
  desktop: "In Chrome or Edge, choose the install icon in the address bar if available. In Safari on Mac, choose File → Add to Dock."
};
function guide(value) {
  platforms.forEach(b => b.setAttribute("aria-pressed", String(b.dataset.os === value)));
  instructions.textContent = guides[value];
}
platforms.forEach(b => b.addEventListener("click", () => guide(b.dataset.os)));
const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
guide(ios ? "ios" : /Android/.test(navigator.userAgent) ? "android" : "desktop");
let promptEvent;
const standalone = matchMedia("(display-mode: standalone)").matches || navigator.standalone;
function installed() {
  installNow.hidden = true;
  installResult.textContent = "SkyDrive Demo is installed on this device.";
}
window.addEventListener("beforeinstallprompt", event => {
  event.preventDefault();
  promptEvent = event;
  if (!standalone) installNow.hidden = false;
});
window.addEventListener("appinstalled", installed);
installNow.addEventListener("click", async () => {
  if (!promptEvent) return;
  const event = promptEvent;
  promptEvent = null;
  installNow.hidden = true;
  try {
    await event.prompt();
    if ((await event.userChoice).outcome === "dismissed") installResult.textContent = "You can install later from the browser menu.";
  } catch {
    installResult.textContent = "Use the browser menu steps below to install.";
  }
});
document.querySelector("#copy-url").addEventListener("click", async event => {
  const button = event.currentTarget;
  const link = document.querySelector(".handoff a");
  try {
    await navigator.clipboard.writeText(link.href);
    button.textContent = "Copied!";
    setTimeout(() => { button.textContent = "Copy link"; }, 2200);
  } catch {
    const range = document.createRange();
    range.selectNodeContents(link);
    const selection = window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    button.textContent = "Copy selected link";
  }
});
if (standalone) installed();
if ("serviceWorker" in navigator && ["https:", "http:"].includes(location.protocol)) {
  navigator.serviceWorker.register("/sw.js").catch(() => {
    installResult.textContent = "Offline mode is unavailable in this browser. You can still use the demo online.";
  });
}
