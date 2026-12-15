"use strict";

const menu = document.querySelector("#menu");
const links = document.querySelector("#nav-links");

function setMenu(open) {
  links.classList.toggle("visible", open);
  menu.setAttribute("aria-expanded", String(open));
}
menu.addEventListener("click", () => setMenu(!links.classList.contains("visible")));
document.addEventListener("click", event => {
  if (!menu.contains(event.target)) setMenu(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && links.classList.contains("visible")) {
    setMenu(false);
    menu.focus();
  }
});

const steps = document.querySelectorAll("#steps details");
const slides = document.querySelectorAll(".slide");
steps.forEach((step, index) => {
  step.addEventListener("toggle", () => {
    if (!step.open) return;
    slides.forEach((slide, i) => { slide.hidden = index !== i; });
    steps.forEach(other => { if (other !== step) other.open = false; });
  });
});

const waveform = document.querySelector(".waveform");
const heights = [12, 28, 48, 31, 13, 38, 62, 91, 57, 44, 22, 35, 62, 100, 74, 38, 54, 24, 12, 35, 51, 73, 42, 27, 12, 18];
heights.forEach((height, i) => {
  const bar = document.createElement("i");
  bar.style.setProperty("--height", height + "%");
  bar.style.setProperty("--delay", -((i * 133) % 1800) + "ms");
  waveform.append(bar);
});

// Both microphones are illustrations. There is no media or network access.
const heroMic = document.querySelector(".mic-pill");
const demoMic = document.querySelector("#demo-mic");
const statusLine = document.querySelector("#status");
function setMicrophone(button, on) {
  button.setAttribute("aria-pressed", String(on));
  button.querySelector("use").setAttribute("href", on ? "#mic" : "#muted");
  button.querySelector("span:last-child").textContent = on ? "Mic on" : "Mic off";
  button.title = on ? "Mute simulated microphone" : "Unmute simulated microphone";
  if (button === demoMic) {
    renderSession();
  }
}
[heroMic, demoMic].forEach(button => button.addEventListener("click", () => {
  setMicrophone(button, button.getAttribute("aria-pressed") !== "true");
}));

const demo = document.querySelector("#demo");
const screenArea = demo.querySelector(".demo-screen");
const desktop = document.querySelector(".device .desktop").cloneNode(true);
const pointer = desktop.querySelector(".pointer");
screenArea.prepend(desktop);
desktop.addEventListener("click", event => {
  const rect = desktop.getBoundingClientRect();
  pointer.style.left = Math.min(97, 100 * (event.clientX - rect.left) / rect.width) + "%";
  pointer.style.top = Math.min(93, 100 * (event.clientY - rect.top) / rect.height) + "%";
});

const skydive = demo.querySelector("#demo-skydive");
const voice = demo.querySelector("#demo-voice");
const escapeTwice = demo.querySelector("#demo-esc");
const banner = demo.querySelector("#demo-session");
const pressed = button => button.getAttribute("aria-pressed") === "true";

function renderSession() {
  const open = pressed(skydive);
  const sharing = pressed(demoMic);
  voice.disabled = escapeTwice.disabled = banner.hidden = !open;
  if (!open) voice.setAttribute("aria-pressed", "false");
  banner.textContent = !pressed(voice) ? "Skydive · Text" :
    sharing ? "Skydive · Voice ready" : "Skydive · Mic off";
  statusLine.textContent = !sharing ? "Simulated microphone is off." :
    pressed(voice) ? "Simulated voice input from your phone." :
    "Mic on · Simulated input to CrossDesk Microphone.";
}
for (const button of [skydive, voice, escapeTwice]) {
  button.addEventListener("click", () => {
    const target = button === escapeTwice ? skydive : button;
    target.setAttribute("aria-pressed", String(button !== escapeTwice && !pressed(target)));
    renderSession();
  });
}

const note = demo.querySelector(".note");
const noteText = demo.querySelector("#note");
const notesButton = demo.querySelector("#notes");
function setNote(open) {
  note.hidden = !open;
  notesButton.setAttribute("aria-expanded", String(open));
  notesButton.textContent = open ? "Close Notes" : "Open Notes";
  if (open) noteText.focus();
}
notesButton.addEventListener("click", () => setNote(note.hidden));
demo.querySelector(".note-close").addEventListener("click", () => {
  setNote(false);
  notesButton.focus();
});
function resetDemo() {
  noteText.value = "";
  setNote(false);
  skydive.setAttribute("aria-pressed", "false");
  setMicrophone(demoMic, false);
  pointer.style.removeProperty("left");
  pointer.style.removeProperty("top");
}
demo.addEventListener("close", resetDemo);
demo.querySelector("#reset").addEventListener("click", resetDemo);

document.querySelectorAll("[data-open]").forEach(trigger => {
  const dialog = document.getElementById(trigger.dataset.open);
  trigger.setAttribute("aria-haspopup", "dialog");
  trigger.addEventListener("click", () => dialog.showModal());
});
document.querySelectorAll("dialog").forEach(dialog => {
  dialog.addEventListener("click", event => {
    if (event.target !== dialog) return;
    const rect = dialog.getBoundingClientRect();
    if (event.clientX < rect.left || event.clientX > rect.right ||
        event.clientY < rect.top || event.clientY > rect.bottom) dialog.close();
  });
});
