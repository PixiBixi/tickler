// Theme toggle, copy buttons, click-to-load video, scroll reveals, offscreen pause and the screenshot lightbox.
const root = document.documentElement;
root.classList.remove("no-js");

const setTheme = (theme: string) => {
  root.dataset.theme = theme;
  try {
    localStorage.setItem("tickler-theme", theme);
  } catch {}
};
document.querySelectorAll<HTMLButtonElement>("[data-theme-toggle]").forEach((b) =>
  b.addEventListener("click", () => setTheme(root.dataset.theme === "dark" ? "light" : "dark")),
);

document.querySelectorAll<HTMLButtonElement>("[data-copy]").forEach((btn) => {
  // The label is read once: a second click while "Copied" shows must not store it as the label.
  const label = btn.textContent;
  let timer: ReturnType<typeof setTimeout> | undefined;
  btn.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(btn.dataset.copy ?? "");
      btn.textContent = btn.dataset.copied ?? label;
      clearTimeout(timer);
      timer = setTimeout(() => (btn.textContent = label), 1400);
    } catch {}
  });
});

// The demo mp4 is only fetched on click (play or a chapter); until then the poster stands in.
const demo = document.querySelector<HTMLElement>("[data-video]");
let video: HTMLVideoElement | null = null;
const play = (at?: number) => {
  if (!demo) return;
  if (!video) {
    video = document.createElement("video");
    video.src = demo.dataset.video ?? "";
    video.controls = true;
    video.playsInline = true;
    video.setAttribute("aria-label", demo.dataset.label ?? "");
    demo.replaceChildren(video);
  }
  const v = video;
  const go = () => {
    if (at !== undefined) v.currentTime = at;
    void v.play();
  };
  if (v.readyState >= 1) go();
  else v.addEventListener("loadedmetadata", go, { once: true });
};
demo?.querySelector("button")?.addEventListener("click", () => play());
document.querySelectorAll<HTMLButtonElement>("[data-seek]").forEach((b) =>
  b.addEventListener("click", () => play(Number(b.dataset.seek))),
);

const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const reveals = document.querySelectorAll(".reveal, .enter");
if (reduce || !("IntersectionObserver" in window)) {
  reveals.forEach((el) => el.classList.add("in"));
} else {
  const io = new IntersectionObserver(
    (entries) =>
      entries.forEach((e) => {
        if (e.isIntersecting) {
          e.target.classList.add("in");
          io.unobserve(e.target);
        }
      }),
    { rootMargin: "0px 0px -10% 0px" },
  );
  reveals.forEach((el) => io.observe(el));
}

// The looping hero scene pauses offscreen and in hidden tabs.
const loops = document.querySelectorAll("[data-loop]");
const vis = new IntersectionObserver((entries) =>
  entries.forEach((e) => e.target.classList.toggle("paused", !e.isIntersecting)),
);
loops.forEach((el) => vis.observe(el));
document.addEventListener("visibilitychange", () =>
  loops.forEach((el) => el.classList.toggle("paused", document.hidden)),
);

const dialog = document.querySelector<HTMLDialogElement>("dialog.lightbox");
const big = dialog?.querySelector("img");
if (dialog && big) {
  dialog.querySelector(".close")?.addEventListener("click", () => dialog.close());
  dialog.addEventListener("click", (e) => {
    if (e.target === dialog) dialog.close();
  });
  document.querySelectorAll<HTMLButtonElement>("[data-zoom]").forEach((z) =>
    z.addEventListener("click", () => {
      big.src = z.dataset.zoom ?? "";
      big.alt = z.querySelector("img")?.alt ?? "";
      dialog.showModal();
    }),
  );
}

// Hub: hovering a pill previews what Tickler does with that tool, a click keeps it shown. Every text is
// already in the page, stacked in one cell, so the panel never changes height.
const nodes = [...document.querySelectorAll<HTMLButtonElement>(".orbit .node")];
const texts = [...document.querySelectorAll<HTMLElement>(".hubinfo [data-key]")];
let pinned = "hint";
const show = (key: string) => texts.forEach((el) => el.classList.toggle("on", el.dataset.key === key));
nodes.forEach((node) => {
  const key = node.dataset.key ?? "hint";
  node.addEventListener("mouseenter", () => show(key));
  node.addEventListener("mouseleave", () => show(pinned));
  node.addEventListener("click", () => {
    pinned = pinned === key ? "hint" : key;
    nodes.forEach((n) => n.setAttribute("aria-pressed", String(n.dataset.key === pinned)));
    show(pinned);
  });
});
