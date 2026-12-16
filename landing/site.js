"use strict";

const header = document.querySelector("header");
function updateHeader() {
  header.classList.toggle("scrolled", window.scrollY > 4);
}
updateHeader();
window.addEventListener("scroll", updateHeader, { passive: true });

const menu = document.querySelector("#menu");
const links = document.querySelector("#nav-links");

function setMenu(open) {
  links.classList.toggle("visible", open);
  menu.setAttribute("aria-expanded", String(open));
}
menu.addEventListener("click", () => {
  const open = !links.classList.contains("visible");
  setMenu(open);
  if (open) links.querySelector("a").focus({ preventScroll: true });
});
header.addEventListener("focusout", event => {
  if (event.relatedTarget && !header.contains(event.relatedTarget)) setMenu(false);
});
document.addEventListener("click", event => {
  if (!menu.contains(event.target)) setMenu(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && links.classList.contains("visible")) {
    setMenu(false);
    menu.focus();
  }
});

// Keep the actual download a direct link. The guide never opens Settings on its own.
const macGuide = document.querySelector("#mac-guide");
const isMac = /Mac/.test(navigator.platform) && navigator.maxTouchPoints <= 1;
document.querySelector("#mac-settings").hidden = !isMac;
document.querySelectorAll(".get-app.mac, .mac-help").forEach(link => {
  link.addEventListener("click", event => {
    if (!macGuide.showModal || event.button !== 0 || event.metaKey || event.ctrlKey ||
        event.shiftKey || event.altKey || event.defaultPrevented) return;
    if (link.classList.contains("mac-help")) event.preventDefault();
    macGuide.showModal();
    macGuide.scrollTop = 0;
  });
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

// A link to the Skydive step should also reveal its instructions and illustration.
function revealSkydive() {
  if (location.hash !== "#skydive") return;
  const step = document.querySelector("#skydive");
  step.open = true;
  step.scrollIntoView({ block: "start" });
}
window.addEventListener("hashchange", revealSkydive);
document.querySelectorAll('a[href="#skydive"]').forEach(link => {
  link.addEventListener("click", () => {
    if (location.hash === link.hash) revealSkydive();
  });
});
revealSkydive();

const waveforms = document.querySelectorAll(".waveform");
const heights = [12, 28, 48, 31, 13, 38, 62, 91, 57, 44, 22, 35, 62, 100, 74, 38, 54, 24, 12, 35, 51, 73, 42, 27, 12, 18];
heights.forEach((height, i) => {
  const bar = document.createElement("i");
  bar.style.setProperty("--height", height + "%");
  bar.style.setProperty("--delay", -((i * 133) % 1800) + "ms");
  waveforms.forEach(waveform => waveform.append(bar.cloneNode()));
});

// Both microphones are illustrations. There is no media or network access.
const heroMic = document.querySelector(".mic-pill");
const demoMic = document.querySelector("#demo-mic");
const demoVoice = document.querySelector(".demo-voice");
const statusLine = document.querySelector("#status");
function setMicrophone(button, on) {
  if (button === demoMic) demoVoice.hidden = !on;
  button.setAttribute("aria-pressed", String(on));
  button.querySelector("use").setAttribute("href", on ? "#mic" : "#muted");
  button.querySelector("span:last-child").textContent = on ? "Mic live" : "Mic off";
  button.title = on ? "Mute simulated microphone" : "Unmute simulated microphone";
}

const demo = document.querySelector("#demo");
const desktop = document.querySelector(".device .desktop").cloneNode(true);
const pointer = desktop.querySelector(".pointer");
demo.querySelector(".demo-screen").prepend(desktop);
const toolbar = demo.querySelector(".demo-bar");
const keyboard = demo.querySelector("#keyboard");
const note = demo.querySelector("#note");
const more = demo.querySelector("#more");
const options = demo.querySelector("#options");
const sound = demo.querySelector("#sound");
const mode = demo.querySelector("#mode");
const ended = demo.querySelector("#ended");
const reconnect = demo.querySelector("#reconnect");
const askSkydive = demo.querySelector("#ask-skydive");
const assistantStatus = desktop.querySelector(".skydive-bar span");
const packingList = "Packing list\n• Passport\n• Charger";
const pressed = button => button.getAttribute("aria-pressed") === "true";

demoMic.addEventListener("click", () => {
  setMicrophone(demoMic, !pressed(demoMic));
  statusLine.textContent = pressed(demoMic) ? "Simulated mic live · Tap again to mute" : "Connected · Mic off";
});

function showKeyboard(open) {
  note.parentElement.hidden = !open;
  keyboard.setAttribute("aria-expanded", String(open));
  if (open) note.focus();
}

// A local example. Keep the visitor’s scratch note intact.
askSkydive.addEventListener("click", () => {
  showOptions(false);
  if (!note.value.includes(packingList)) {
    const updated = note.value ? note.value + "\n" + packingList : packingList;
    if (updated.length > note.maxLength) {
      statusLine.textContent = "Free up some space in Notes to add the packing list.";
      return;
    }
    note.value = updated;
  }
  note.parentElement.hidden = false;
  keyboard.setAttribute("aria-expanded", "true");
  note.scrollTop = note.scrollHeight;
  assistantStatus.textContent = "Done";
  statusLine.textContent = "Skydive opened Notes and made a packing list in the demo.";
});

function showOptions(open) {
  options.hidden = !open;
  more.setAttribute("aria-expanded", String(open));
}

function setSound(on) {
  sound.setAttribute("aria-pressed", String(on));
  sound.textContent = on ? "Mac audio on" : "Mac audio off";
}

keyboard.addEventListener("click", () => {
  showOptions(false);
  showKeyboard(note.parentElement.hidden);
});
demo.querySelector(".note-close").addEventListener("click", () => {
  showKeyboard(false);
  keyboard.focus();
});
more.addEventListener("click", () => {
  showKeyboard(false);
  showOptions(options.hidden);
});
sound.addEventListener("click", () => {
  setSound(!pressed(sound));
  statusLine.textContent = "Simulated " + sound.textContent;
});

function setTrackpad(on) {
  mode.setAttribute("aria-pressed", String(on));
  mode.textContent = on ? "Trackpad" : "Touch";
  mode.title = on ? "Switch to touch" : "Switch to trackpad";
}

mode.addEventListener("click", () => {
  setTrackpad(!pressed(mode));
  statusLine.textContent = pressed(mode) ? "Drag across the desktop to steer the pointer." : "Tap anywhere on the desktop.";
});

let drag;
function movePointer(event) {
  if (!drag || drag.id !== event.pointerId) return;
  const rect = desktop.getBoundingClientRect();
  const x = (event.clientX - rect.left + drag.dx) / rect.width;
  const y = (event.clientY - rect.top + drag.dy) / rect.height;
  pointer.style.left = Math.max(0, Math.min(97, 100 * x)) + "%";
  pointer.style.top = Math.max(0, Math.min(93, 100 * y)) + "%";
}
desktop.addEventListener("pointerdown", event => {
  if (!event.isPrimary || event.button !== 0) return;
  showOptions(false);
  desktop.setPointerCapture(event.pointerId);
  const rect = pointer.getBoundingClientRect();
  drag = {
    id: event.pointerId,
    dx: pressed(mode) ? rect.left - event.clientX : 0,
    dy: pressed(mode) ? rect.top - event.clientY : 0
  };
  movePointer(event);
});
desktop.addEventListener("pointermove", movePointer);
desktop.addEventListener("lostpointercapture", () => { drag = null; });
desktop.addEventListener("dragstart", event => event.preventDefault());

function resetSession(connected = true) {
  setMicrophone(demoMic, false);
  showOptions(false);
  showKeyboard(false);
  setTrackpad(false);
  setSound(true);
  note.value = "";
  pointer.removeAttribute("style");
  ended.hidden = connected;
  askSkydive.hidden = !connected;
  assistantStatus.textContent = "Running";
  toolbar.hidden = !connected;
  statusLine.textContent = connected ? "Connected · Mic off" : "Disconnected · Mic off";
}

demo.querySelector("#disconnect").addEventListener("click", () => {
  resetSession(false);
  reconnect.focus();
});
reconnect.addEventListener("click", () => {
  resetSession();
  demoMic.focus();
});
demo.querySelector("#reset").addEventListener("click", () => resetSession());
document.querySelectorAll('[data-open="demo"]').forEach(button => {
  button.addEventListener("click", () => {
    resetSession();
    demo.showModal();
  });
});
demo.addEventListener("close", () => resetSession());
for (const dialog of [demo, macGuide]) {
  dialog.addEventListener("click", event => {
    if (event.target !== dialog) return;
    const rect = dialog.getBoundingClientRect();
    if (event.clientX < rect.left || event.clientX > rect.right ||
        event.clientY < rect.top || event.clientY > rect.bottom) dialog.close();
  });
}

// Firestore accepts creates only. No email addresses in document IDs or URLs.
const signup = document.querySelector("#signup");
const address = signup.querySelector("#email");
const submit = signup.querySelector("button");
const result = document.querySelector("#result");
const database = "projects/personal-projects-e8a07/databases/(default)";
const emailPattern = /^[a-zA-Z0-9!#$%&'*+/=?^_{}|~-]+([.][a-zA-Z0-9!#$%&'*+/=?^_{}|~-]+)*@[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?([.][a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)+$/;
address.addEventListener("input", () => {
  address.setCustomValidity("");
  result.textContent = "";
});
signup.addEventListener("submit", async event => {
  event.preventDefault();
  if (submit.disabled || signup.hidden) return;
  const email = address.value.trim();
  if (!emailPattern.test(email)) {
    address.setCustomValidity("Enter a complete email address, like you@example.com.");
    address.reportValidity();
    return;
  }
  submit.disabled = true;
  address.readOnly = true;
  submit.textContent = "Saving…";
  result.textContent = "";
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch("https://firestore.googleapis.com/v1/" + database + "/documents:commit", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      credentials: "omit",
      signal: controller.signal,
      body: JSON.stringify({ writes: [{
        update: {
          name: database + "/documents/skyDriveWaitlist/" + crypto.randomUUID(),
          fields: { email: { stringValue: email } }
        },
        currentDocument: { exists: false },
        updateTransforms: [{ fieldPath: "createdAt", setToServerValue: "REQUEST_TIME" }]
      }] })
    });
    if (!response.ok || !(await response.json()).commitTime) throw new Error("Signup failed");
    signup.reset();
    signup.hidden = true;
    result.textContent = "You’re on the SkyDrive waitlist.";
    result.focus();
  } catch {
    result.textContent = "We couldn’t confirm your signup. Please try again.";
  } finally {
    clearTimeout(timeout);
    submit.disabled = false;
    address.readOnly = false;
    submit.textContent = "Join waitlist";
  }
});
