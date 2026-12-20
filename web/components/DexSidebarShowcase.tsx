"use client";

import { useState } from "react";
import { AnimatePresence, motion } from "framer-motion";
import {
  AppWindow,
  AudioLines,
  Columns2,
  FolderOpen,
  Laptop,
  Maximize2,
  Mic,
  Minimize2,
  PanelLeft,
  Smartphone,
  Volume2,
  ZoomIn,
  ZoomOut,
} from "lucide-react";

type SidebarState = "pill" | "rail" | "expanded";
type AudioTarget = "Mac" | "Phone" | "Both";

const MOCK_APPS = [
  { id: "notes", name: "Samsung Notes", category: "Productivity" },
  { id: "browser", name: "Samsung Internet", category: "Web" },
  { id: "myfiles", name: "My Files", category: "Storage" },
  { id: "terminal", name: "Termux", category: "Dev" },
];

export function DexSidebarShowcase() {
  const [sidebarState, setSidebarState] = useState<SidebarState>("rail");
  const [zoomPct, setZoomPct] = useState(100);
  const [snapMode, setSnapMode] = useState<"left" | "right" | "full">("full");
  const [activeApp, setActiveApp] = useState("notes");
  const [audioTarget, setAudioTarget] = useState<AudioTarget>("Mac");
  const [phoneMic, setPhoneMic] = useState(false);

  return (
    <section className="mx-auto w-full max-w-6xl px-4 py-14">
      <div className="mb-8 flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold tracking-wider text-indigo-300 uppercase">
            <PanelLeft className="h-3.5 w-3.5" />
            Interactive Cockpit Preview
          </span>
          <h2 className="mt-2 text-2xl font-bold tracking-tight text-white sm:text-4xl">
            Try the DeX Floating Sidebar &amp; Audio Router
          </h2>
        </div>

        <div className="inline-flex rounded-2xl border border-white/10 bg-[#09101f] p-1 text-xs">
          {(
            [
              { id: "pill", label: "Floating Pill" },
              { id: "rail", label: "2-Col Rail" },
              { id: "expanded", label: "Expanded" },
            ] as const
          ).map((tab) => (
            <button
              key={tab.id}
              type="button"
              onClick={() => setSidebarState(tab.id)}
              className={`rounded-xl px-3.5 py-1.5 font-semibold transition ${
                sidebarState === tab.id
                  ? "bg-indigo-400 text-slate-950"
                  : "text-slate-300 hover:text-white"
              }`}
            >
              {tab.label}
            </button>
          ))}
        </div>
      </div>

      <div className="grid gap-6 lg:grid-cols-[1.25fr_1fr]">
        {/* Simulated DeX Window + Sidebar */}
        <div className="relative flex min-h-[340px] items-center justify-between gap-4 overflow-hidden rounded-3xl border border-white/10 bg-gradient-to-br from-[#0b1326] via-[#070b14] to-[#081020] p-5">
          {/* Simulated Floating Sidebar */}
          <motion.div
            layout
            transition={{ type: "spring", stiffness: 360, damping: 30 }}
            className="z-10 shrink-0 rounded-2xl border border-white/15 bg-[#0f172a]/90 p-2.5 shadow-2xl backdrop-blur-xl"
          >
            {sidebarState === "pill" && (
              <div className="flex flex-col items-center gap-2 py-1">
                <div className="h-1.5 w-6 rounded-full bg-slate-500/70" />
                <button
                  type="button"
                  onClick={() => setSidebarState("rail")}
                  className="flex h-9 w-9 items-center justify-center rounded-xl bg-cyan-400/15 text-cyan-300 hover:bg-cyan-400/25"
                  title="Expand Rail"
                >
                  <Maximize2 className="h-4 w-4" />
                </button>
              </div>
            )}

            {sidebarState === "rail" && (
              <div className="grid w-20 grid-cols-2 gap-1.5">
                <button
                  type="button"
                  onClick={() => setSnapMode("left")}
                  className={`flex h-8 items-center justify-center rounded-lg border text-[11px] font-medium ${
                    snapMode === "left"
                      ? "border-cyan-400/40 bg-cyan-400/20 text-cyan-200"
                      : "border-white/10 bg-white/5 text-slate-300"
                  }`}
                  title="Snap Left ½"
                >
                  ½ L
                </button>
                <button
                  type="button"
                  onClick={() => setSnapMode("right")}
                  className={`flex h-8 items-center justify-center rounded-lg border text-[11px] font-medium ${
                    snapMode === "right"
                      ? "border-cyan-400/40 bg-cyan-400/20 text-cyan-200"
                      : "border-white/10 bg-white/5 text-slate-300"
                  }`}
                  title="Snap Right ½"
                >
                  ½ R
                </button>
                <button
                  type="button"
                  onClick={() => setZoomPct((z) => Math.min(150, z + 10))}
                  className="flex h-8 items-center justify-center rounded-lg border border-white/10 bg-white/5 text-slate-200 hover:border-cyan-400/35"
                  title="Zoom In"
                >
                  <ZoomIn className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => setZoomPct((z) => Math.max(70, z - 10))}
                  className="flex h-8 items-center justify-center rounded-lg border border-white/10 bg-white/5 text-slate-200 hover:border-cyan-400/35"
                  title="Zoom Out"
                >
                  <ZoomOut className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => setSnapMode("full")}
                  className="col-span-2 flex h-8 items-center justify-center gap-1 rounded-lg border border-white/10 bg-white/5 text-[11px] text-slate-300 hover:text-white"
                >
                  <Columns2 className="h-3.5 w-3.5" />
                  Reset
                </button>
                <button
                  type="button"
                  onClick={() => setSidebarState("pill")}
                  className="col-span-2 flex h-7 items-center justify-center gap-1 rounded-lg bg-white/[0.04] text-[10px] text-slate-400 hover:text-white"
                >
                  <Minimize2 className="h-3 w-3" />
                  Shrink
                </button>
              </div>
            )}

            {sidebarState === "expanded" && (
              <div className="w-48 space-y-3 p-1">
                <div className="flex items-center justify-between text-xs font-semibold text-white">
                  <span>Running DeX Apps</span>
                  <button
                    type="button"
                    onClick={() => setSidebarState("rail")}
                    className="text-[11px] text-cyan-300 hover:underline"
                  >
                    Rail
                  </button>
                </div>
                <div className="space-y-1">
                  {MOCK_APPS.map((app) => (
                    <button
                      key={app.id}
                      type="button"
                      onClick={() => setActiveApp(app.id)}
                      className={`flex w-full items-center justify-between rounded-lg px-2.5 py-1.5 text-left text-xs transition ${
                        activeApp === app.id
                          ? "bg-cyan-400/20 text-cyan-200"
                          : "text-slate-300 hover:bg-white/5"
                      }`}
                    >
                      <span className="flex items-center gap-2 truncate">
                        <AppWindow className="h-3.5 w-3.5 shrink-0" />
                        {app.name}
                      </span>
                    </button>
                  ))}
                </div>
              </div>
            )}
          </motion.div>

          {/* Simulated DeX App Canvas */}
          <div className="relative flex flex-1 flex-col justify-between rounded-2xl border border-white/10 bg-[#050811]/90 p-5 h-64">
            <div className="flex items-center justify-between border-b border-white/10 pb-3">
              <div className="flex items-center gap-2 text-xs font-medium text-white">
                <span className="h-2.5 w-2.5 rounded-full bg-emerald-400" />
                <span>
                  {MOCK_APPS.find((a) => a.id === activeApp)?.name} — DeX Window
                </span>
              </div>
              <div className="flex items-center gap-2 font-mono text-[11px] text-cyan-300">
                <span>Snap: {snapMode.toUpperCase()}</span>
                <span>·</span>
                <span>{zoomPct}%</span>
              </div>
            </div>

            <AnimatePresence mode="wait">
              <motion.div
                key={`${activeApp}-${snapMode}-${zoomPct}`}
                initial={{ opacity: 0, scale: 0.97 }}
                animate={{ opacity: 1, scale: zoomPct / 100 > 1 ? 1.03 : 1 }}
                exit={{ opacity: 0 }}
                transition={{ duration: 0.2 }}
                className={`my-auto rounded-xl border border-cyan-400/20 bg-gradient-to-br from-cyan-500/10 to-indigo-500/10 p-4 ${
                  snapMode === "left"
                    ? "mr-auto w-2/3"
                    : snapMode === "right"
                      ? "ml-auto w-2/3"
                      : "w-full"
                }`}
              >
                <p className="text-xs font-semibold text-white">
                  Live Flex-Display Viewport ({zoomPct}% zoom)
                </p>
                <p className="mt-1 text-[11px] text-slate-300">
                  Resize the macOS window or click Snap ½ / Zoom in the sidebar
                  to test real-time DeX layout control.
                </p>
              </motion.div>
            </AnimatePresence>

            <div className="flex items-center justify-between text-[11px] text-slate-400">
              <span className="flex items-center gap-1.5">
                <FolderOpen className="h-3.5 w-3.5 text-emerald-300" />
                Finder WebDAV Mounted
              </span>
              <span className="font-mono">H.265 · 60 FPS</span>
            </div>
          </div>
        </div>

        {/* Interactive Audio & Telemetry Card */}
        <div className="flex flex-col justify-between rounded-3xl border border-white/10 bg-[#09101f]/85 p-6 backdrop-blur-xl">
          <div>
            <div className="flex items-center justify-between">
              <span className="inline-flex items-center gap-2 text-sm font-semibold text-white">
                <AudioLines className="h-4 w-4 text-indigo-300" />
                Hybrid Audio Router
              </span>
              <span className="rounded-full border border-emerald-400/25 bg-emerald-500/10 px-2.5 py-0.5 font-mono text-[11px] text-emerald-300">
                Wi-Fi :47896
              </span>
            </div>
            <p className="mt-2 text-xs leading-relaxed text-slate-400">
              Switch output seamlessly between Mac speakers, Galaxy phone, or
              both — automatically bridging over Wi-Fi when ADB is absent.
            </p>

            <div className="mt-5 grid grid-cols-3 gap-2">
              {(
                [
                  { id: "Mac", icon: Laptop },
                  { id: "Phone", icon: Smartphone },
                  { id: "Both", icon: Volume2 },
                ] as const
              ).map(({ id, icon: Icon }) => (
                <button
                  key={id}
                  type="button"
                  onClick={() => setAudioTarget(id)}
                  className={`flex flex-col items-center gap-1.5 rounded-2xl border py-3 text-xs font-semibold transition ${
                    audioTarget === id
                      ? "border-indigo-400/50 bg-indigo-500/20 text-white"
                      : "border-white/10 bg-white/[0.03] text-slate-400 hover:text-white"
                  }`}
                >
                  <Icon className="h-4 w-4" />
                  {id}
                </button>
              ))}
            </div>

            <button
              type="button"
              onClick={() => setPhoneMic((v) => !v)}
              className={`mt-3 flex w-full items-center justify-between rounded-2xl border px-4 py-3 text-xs font-semibold transition ${
                phoneMic
                  ? "border-emerald-400/40 bg-emerald-500/15 text-emerald-200"
                  : "border-white/10 bg-white/[0.03] text-slate-300 hover:border-white/20"
              }`}
            >
              <span className="flex items-center gap-2">
                <Mic className="h-4 w-4" />
                Use Phone as Mac Microphone
              </span>
              <span className="font-mono text-[11px]">
                {phoneMic ? "ACTIVE" : "OFF"}
              </span>
            </button>
          </div>

          <div className="mt-5 grid grid-cols-3 gap-2 rounded-2xl border border-white/10 bg-[#050811]/80 p-3 text-center">
            <div>
              <div className="text-[10px] text-slate-400 uppercase">Route</div>
              <div className="mt-0.5 font-mono text-xs font-semibold text-white">
                {audioTarget}
              </div>
            </div>
            <div>
              <div className="text-[10px] text-slate-400 uppercase">RTT</div>
              <div className="mt-0.5 font-mono text-xs font-semibold text-cyan-300">
                12 ms
              </div>
            </div>
            <div>
              <div className="text-[10px] text-slate-400 uppercase">Drift</div>
              <div className="mt-0.5 font-mono text-xs font-semibold text-emerald-300">
                +4 ppm
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
