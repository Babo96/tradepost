"use strict";

/* Copy buttons and a small scroll-spy for the API docs. */

document.querySelectorAll("[data-code]").forEach((block) => {
  const button = block.querySelector(".code-copy");
  const code = block.querySelector("pre");
  if (!button || !code) return;
  button.addEventListener("click", async () => {
    const text = code.textContent;
    let copied = false;
    try {
      if (navigator.clipboard && window.isSecureContext) {
        await navigator.clipboard.writeText(text);
        copied = true;
      }
    } catch (_) { /* fall through */ }
    if (!copied) {
      const area = document.createElement("textarea");
      area.value = text;
      area.setAttribute("readonly", "");
      area.style.position = "fixed";
      area.style.top = "-1000px";
      document.body.append(area);
      area.select();
      try { copied = document.execCommand("copy"); } catch (_) { /* ignore */ }
      area.remove();
    }
    button.textContent = copied ? "Copied" : "Copy failed";
    button.classList.toggle("copied", copied);
    clearTimeout(button._timer);
    button._timer = setTimeout(() => {
      button.textContent = "Copy";
      button.classList.remove("copied");
    }, 1500);
  });
});

const links = [...document.querySelectorAll(".docs-toc a[href^='#']")];
const sections = links
  .map((link) => document.getElementById(link.getAttribute("href").slice(1)))
  .filter(Boolean);

if (sections.length && "IntersectionObserver" in window) {
  const byId = new Map(links.map((link) => [link.getAttribute("href").slice(1), link]));
  const observer = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      for (const link of links) link.classList.remove("is-active");
      const link = byId.get(entry.target.id);
      if (link) link.classList.add("is-active");
    }
  }, { rootMargin: "-96px 0px -62% 0px", threshold: 0 });
  for (const section of sections) observer.observe(section);
}
