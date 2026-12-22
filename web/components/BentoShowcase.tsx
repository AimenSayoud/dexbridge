"use client";

import { useState } from "react";
import { motion } from "framer-motion";
import {
  AudioLines,
  Bot,
  Check,
  FolderSync,
  MonitorSmartphone,
  QrCode,
  Sparkles,
} from "lucide-react";
import { BENTO_FEATURES, BridgeMode } from "@/lib/galaxdeck-data";

const ACCENT_MAP = {
  cyan: "from-cyan-500/20 via-sky-500/5 to-transparent border-cyan-400/25 text-cyan-300",
  emerald:
    "from-emerald-500/20 via-teal-500/5 to-transparent border-emerald-400/25 text-emerald-300",
  indigo:
    "from-indigo-500/20 via-blue-500/5 to-transparent border-indigo-400/25 text-indigo-300",
  amber:
    "from-amber-500/20 via-orange-500/5 to-transparent border-amber-400/25 text-amber-300",
  violet:
    "from-violet-500/20 via-purple-500/5 to-transparent border-violet-400/25 text-violet-300",
};

const ICON_MAP = {
  "dex-stream": MonitorSmartphone,
  "file-sharing": FolderSync,
  "audio-routing": AudioLines,
  "qr-recovery": QrCode,
  "agent-bridge": Bot,
};

export function BentoShowcase({ mode }: { mode: BridgeMode }) {
  const [dexTransport, setDexTransport] = useState<"usb" | "wifi">("usb");

  return (
    <section id="features" className="mx-auto w-full max-w-6xl px-4 py-14">
      <div className="mb-10 flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold tracking-wider text-cyan-300 uppercase">
            <Sparkles className="h-3.5 w-3.5" />
            Bento Capabilities
          </span>
          <h2 className="mt-2 text-2xl font-bold tracking-tight text-white sm:text-4xl">
            Built for daily Mac + Samsung workflow
          </h2>
        </div>
        <p className="max-w-md text-sm text-slate-400">
          Cards dynamically highlight based on your selected bridge mode above
          so you see what runs with zero cables vs. full DeX.
        </p>
      </div>

      <div className="grid gap-4 md:grid-cols-6">
        {BENTO_FEATURES.map((feature, idx) => {
          const active = feature.modes.includes(mode);
          const Icon =
            ICON_MAP[feature.id as keyof typeof ICON_MAP] ?? MonitorSmartphone;
          const isWide = feature.span === "wide";
          const colClass = isWide
            ? "md:col-span-4"
            : idx === 1
              ? "md:col-span-2"
              : "md:col-span-2";

          return (
            <motion.article
              key={feature.id}
              layout
              initial={{ opacity: 0, y: 16 }}
              whileInView={{ opacity: 1, y: 0 }}
              viewport={{ once: true, margin: "-40px" }}
              transition={{ duration: 0.35, delay: idx * 0.05 }}
              className={`group relative overflow-hidden rounded-3xl border bg-[#09101f]/85 p-6 backdrop-blur-xl transition-all duration-300 ${colClass} ${
                active
                  ? "border-white/15 opacity-100 hover:-translate-y-0.5 hover:border-cyan-400/35 hover:shadow-[0_20px_50px_rgba(6,182,212,0.12)]"
                  : "border-white/5 opacity-35 saturate-50"
              }`}
            >
              <div
                className={`pointer-events-none absolute inset-0 bg-gradient-to-br opacity-45 transition-opacity group-hover:opacity-75 ${ACCENT_MAP[feature.accent].split(" ").slice(0, 3).join(" ")}`}
              />

              <div className="relative z-10 flex h-full flex-col justify-between gap-5">
                <div>
                  <div className="flex items-center justify-between gap-2">
                    <div
                      className={`inline-flex h-10 w-10 items-center justify-center rounded-xl border bg-[#050811]/70 ${ACCENT_MAP[feature.accent].split(" ").slice(3).join(" ")}`}
                    >
                      <Icon className="h-5 w-5" />
                    </div>
                    <span className="rounded-full border border-white/10 bg-white/5 px-2.5 py-1 font-mono text-[11px] text-slate-300">
                      {feature.tag}
                    </span>
                  </div>

                  <h3 className="mt-4 text-lg font-semibold text-white sm:text-xl">
                    {feature.title}
                  </h3>
                  <p className="mt-1 font-mono text-xs text-cyan-300/80">
                    {feature.subtitle}
                  </p>
                  <p className="mt-3 text-sm leading-relaxed text-slate-300/90">
                    {feature.description}
                  </p>
                </div>

                <div className="space-y-3">
                  {feature.id === "dex-stream" && (
                    <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl border border-white/10 bg-[#050811]/75 p-3">
                      <div className="flex items-center gap-2 text-xs text-slate-300">
                        <span className="font-mono text-cyan-300">
                          {dexTransport === "usb"
                            ? "1920x1080/160 · H.265 · 16M · 60 FPS"
                            : "1920x1080/160 · H.265 · 8M · 60 FPS"}
                        </span>
                      </div>
                      <div className="inline-flex rounded-lg border border-white/10 bg-white/5 p-0.5 text-[11px]">
                        <button
                          type="button"
                          onClick={() => setDexTransport("usb")}
                          className={`rounded-md px-2.5 py-1 font-medium transition ${
                            dexTransport === "usb"
                              ? "bg-cyan-400 text-slate-950"
                              : "text-slate-300 hover:text-white"
                          }`}
                        >
                          USB 3.x
                        </button>
                        <button
                          type="button"
                          onClick={() => setDexTransport("wifi")}
                          className={`rounded-md px-2.5 py-1 font-medium transition ${
                            dexTransport === "wifi"
                              ? "bg-cyan-400 text-slate-950"
                              : "text-slate-300 hover:text-white"
                          }`}
                        >
                          Wi-Fi
                        </button>
                      </div>
                    </div>
                  )}

                  <ul className="space-y-1.5">
                    {feature.highlights.map((item) => (
                      <li
                        key={item}
                        className="flex items-center gap-2 text-xs text-slate-300"
                      >
                        <Check className="h-3.5 w-3.5 shrink-0 text-cyan-400" />
                        <span>{item}</span>
                      </li>
                    ))}
                  </ul>
                </div>
              </div>
            </motion.article>
          );
        })}
      </div>
    </section>
  );
}
