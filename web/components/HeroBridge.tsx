"use client";

import { motion } from "framer-motion";
import {
  AudioLines,
  Download,
  FolderSync,
  Laptop,
  Maximize2,
  MonitorSmartphone,
  QrCode,
  Radio,
  Smartphone,
  Wifi,
  ZoomIn,
} from "lucide-react";
import { BridgeMode, DOWNLOAD_LINKS, MODE_OPTIONS } from "@/lib/galaxdeck-data";

interface HeroBridgeProps {
  mode: BridgeMode;
  onModeChange: (mode: BridgeMode) => void;
}

export function HeroBridge({ mode, onModeChange }: HeroBridgeProps) {
  const activeOption = MODE_OPTIONS.find((m) => m.id === mode) ?? MODE_OPTIONS[0];

  return (
    <section className="mx-auto w-full max-w-6xl px-4 pt-12 pb-16 md:pt-16">
      <div className="flex flex-col items-center text-center">
        <motion.div
          initial={{ opacity: 0, y: 12 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.4 }}
          className="inline-flex items-center gap-2 rounded-full border border-cyan-400/25 bg-cyan-500/10 px-3.5 py-1 text-xs font-medium text-cyan-200 shadow-[0_0_24px_rgba(34,211,238,0.12)]"
        >
          <Radio className="h-3.5 w-3.5 text-cyan-300" />
          <span>scrcpy 5.1 Flex Display · No-ADB Finder WebDAV · Wi-Fi Audio</span>
        </motion.div>

        <motion.h1
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45, delay: 0.06 }}
          className="mt-6 max-w-4xl bg-gradient-to-b from-white via-slate-100 to-slate-400 bg-clip-text text-4xl font-bold tracking-tight text-transparent sm:text-6xl md:leading-[1.06]"
        >
          Your Galaxy &amp; Mac,{" "}
          <span className="bg-gradient-to-r from-cyan-300 via-sky-400 to-indigo-400 bg-clip-text text-transparent">
            unified without friction.
          </span>
        </motion.h1>

        <motion.p
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45, delay: 0.12 }}
          className="mt-5 max-w-2xl text-base leading-relaxed text-slate-400 sm:text-lg"
        >
          Stream resizable 60 FPS One UI 8 DeX with a floating macOS sidebar,
          mount phone storage directly in Finder without USB or ADB, and route
          audio across devices over Wi-Fi.
        </motion.p>

        {/* Direct Download CTAs */}
        <motion.div
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45, delay: 0.15 }}
          className="mt-7 flex flex-wrap items-center justify-center gap-3"
        >
          <a
            href={DOWNLOAD_LINKS.macosZip}
            className="inline-flex items-center gap-2 rounded-2xl bg-gradient-to-r from-cyan-300 to-sky-400 px-5 py-3 text-sm font-semibold text-slate-950 shadow-[0_0_28px_rgba(34,211,238,0.35)] transition hover:brightness-110"
          >
            <Laptop className="h-4 w-4" />
            Download for macOS
            <Download className="h-3.5 w-3.5 opacity-80" />
          </a>
          <a
            href={DOWNLOAD_LINKS.androidApk}
            className="inline-flex items-center gap-2 rounded-2xl border border-emerald-400/35 bg-emerald-500/15 px-5 py-3 text-sm font-semibold text-emerald-200 transition hover:bg-emerald-500/25"
          >
            <Smartphone className="h-4 w-4" />
            Download Android APK
            <Download className="h-3.5 w-3.5 opacity-80" />
          </a>
        </motion.div>

        {/* Interactive Bridge Mode Switcher */}
        <motion.div
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45, delay: 0.18 }}
          className="mt-8 flex flex-col items-center gap-3"
        >
          <div className="inline-flex flex-wrap items-center justify-center gap-1 rounded-2xl border border-white/10 bg-[#0b1222]/90 p-1.5 backdrop-blur-md">
            {MODE_OPTIONS.map((opt) => {
              const selected = opt.id === mode;
              return (
                <button
                  key={opt.id}
                  type="button"
                  onClick={() => onModeChange(opt.id)}
                  className={`relative rounded-xl px-4 py-2 text-xs font-semibold transition-colors sm:text-sm ${
                    selected
                      ? "text-slate-950"
                      : "text-slate-300 hover:text-white"
                  }`}
                >
                  {selected && (
                    <motion.span
                      layoutId="active-mode-pill"
                      transition={{ type: "spring", stiffness: 420, damping: 32 }}
                      className="absolute inset-0 rounded-xl bg-gradient-to-r from-cyan-300 to-sky-400 shadow-[0_0_20px_rgba(34,211,238,0.35)]"
                    />
                  )}
                  <span className="relative z-10">{opt.label}</span>
                </button>
              );
            })}
          </div>
          <p className="text-xs text-slate-400 sm:text-sm">
            <span className="mr-2 rounded-md border border-white/10 bg-white/5 px-2 py-0.5 font-mono text-[11px] text-cyan-300">
              {activeOption.badge}
            </span>
            {activeOption.tagline}
          </p>
        </motion.div>
      </div>

      {/* Live Interactive Mac <-> Galaxy Bridge Showcase */}
      <motion.div
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.55, delay: 0.24 }}
        className="relative mt-12 rounded-3xl border border-white/10 bg-gradient-to-b from-white/[0.06] to-white/[0.01] p-4 shadow-[0_30px_90px_rgba(0,0,0,0.65)] backdrop-blur-xl sm:p-6"
      >
        <div className="grid items-center gap-6 lg:grid-cols-[260px_1fr_260px]">
          {/* macOS Cockpit Node */}
          <div className="rounded-2xl border border-white/10 bg-[#09101f]/90 p-4">
            <div className="flex items-center gap-3">
              <img
                src="/assets/icon.png"
                alt="GalaxDeck macOS Icon"
                className="h-11 w-11 rounded-xl border border-cyan-400/30 object-cover"
              />
              <div>
                <div className="flex items-center gap-1.5 text-sm font-semibold text-white">
                  <Laptop className="h-4 w-4 text-cyan-300" />
                  macOS Cockpit
                </div>
                <p className="text-xs text-slate-400">Menubar + DeX Sidebar</p>
              </div>
            </div>

            <div className="mt-4 space-y-2 text-xs">
              <div
                className={`flex items-center justify-between rounded-xl border px-3 py-2 transition ${
                  mode !== "dex"
                    ? "border-emerald-400/30 bg-emerald-500/10 text-emerald-200"
                    : "border-white/5 bg-white/[0.02] text-slate-500"
                }`}
              >
                <span className="flex items-center gap-2">
                  <FolderSync className="h-3.5 w-3.5" />
                  Finder WebDAV
                </span>
                <span className="font-mono text-[11px]">:47895</span>
              </div>
              <div className="flex items-center justify-between rounded-xl border border-indigo-400/30 bg-indigo-500/10 px-3 py-2 text-indigo-200">
                <span className="flex items-center gap-2">
                  <AudioLines className="h-3.5 w-3.5" />
                  AudioBridge
                </span>
                <span className="font-mono text-[11px]">:47896</span>
              </div>
              <div
                className={`flex items-center justify-between rounded-xl border px-3 py-2 transition ${
                  mode !== "no-adb"
                    ? "border-cyan-400/30 bg-cyan-500/10 text-cyan-200"
                    : "border-white/5 bg-white/[0.02] text-slate-500"
                }`}
              >
                <span className="flex items-center gap-2">
                  <MonitorSmartphone className="h-3.5 w-3.5" />
                  DeX Flex Stream
                </span>
                <span className="font-mono text-[11px]">60 FPS</span>
              </div>
            </div>
          </div>

          {/* Center Cover + Animated SVG Beam + Floating Sidebar Preview */}
          <div className="relative flex flex-col items-center">
            {/* Animated Beam Bar */}
            <div className="mb-3 flex w-full items-center justify-center gap-3">
              <svg
                viewBox="0 0 280 24"
                className="hidden h-6 w-full max-w-xs lg:block"
                fill="none"
              >
                <path
                  d="M4 12 H276"
                  stroke="rgba(148,163,184,0.22)"
                  strokeWidth="2"
                  strokeLinecap="round"
                />
                <path
                  d="M4 12 H276"
                  stroke="url(#beamGrad)"
                  strokeWidth="2.5"
                  strokeLinecap="round"
                  className="animate-beam"
                />
                <defs>
                  <linearGradient id="beamGrad" x1="0" y1="0" x2="280" y2="0">
                    <stop offset="0%" stopColor="#22d3ee" />
                    <stop offset="50%" stopColor="#60a5fa" />
                    <stop offset="100%" stopColor="#34d399" />
                  </linearGradient>
                </defs>
              </svg>
            </div>

            <div className="group relative w-full overflow-hidden rounded-2xl border border-white/15 bg-[#060a14] shadow-2xl">
              <img
                src="/assets/cover.png"
                alt="GalaxDeck Workspace Showcase"
                className="aspect-[16/9] w-full object-cover transition-transform duration-700 group-hover:scale-[1.02]"
              />
              <div className="pointer-events-none absolute inset-0 bg-gradient-to-t from-[#050811]/90 via-transparent to-transparent" />

              {/* Simulated Floating DeX Pill Overlay */}
              <div className="absolute bottom-3 left-3 right-3 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/15 bg-[#0b1222]/85 px-3 py-2 backdrop-blur-md">
                <div className="flex items-center gap-2">
                  <span className="h-2 w-2 rounded-full bg-cyan-400" />
                  <span className="text-xs font-medium text-white">
                    DeX Floating Rail
                  </span>
                </div>
                <div className="flex items-center gap-1.5 text-[11px] text-slate-300">
                  <span className="inline-flex items-center gap-1 rounded-md border border-white/10 bg-white/5 px-2 py-0.5">
                    <Maximize2 className="h-3 w-3 text-cyan-300" />
                    Snap ½
                  </span>
                  <span className="inline-flex items-center gap-1 rounded-md border border-white/10 bg-white/5 px-2 py-0.5">
                    <ZoomIn className="h-3 w-3 text-cyan-300" />
                    Zoom
                  </span>
                  <span className="hidden rounded-md border border-emerald-400/25 bg-emerald-500/10 px-2 py-0.5 text-emerald-200 sm:inline">
                    Running Apps
                  </span>
                </div>
              </div>
            </div>
          </div>

          {/* Android Companion Node */}
          <div className="rounded-2xl border border-white/10 bg-[#09101f]/90 p-4">
            <div className="flex items-center gap-3">
              <div className="flex h-11 w-11 items-center justify-center rounded-xl border border-emerald-400/30 bg-emerald-500/10 text-emerald-300">
                <Smartphone className="h-5 w-5" />
              </div>
              <div>
                <div className="text-sm font-semibold text-white">
                  Samsung Galaxy
                </div>
                <p className="text-xs text-slate-400">One UI · Companion KMP</p>
              </div>
            </div>

            <div className="mt-4 space-y-2 text-xs">
              <div className="flex items-center justify-between rounded-xl border border-white/10 bg-white/[0.03] px-3 py-2 text-slate-200">
                <span className="flex items-center gap-2">
                  <Wifi className="h-3.5 w-3.5 text-cyan-300" />
                  Bonjour Peer
                </span>
                <span className="text-[11px] text-emerald-300">Linked</span>
              </div>
              <div className="flex items-center justify-between rounded-xl border border-white/10 bg-white/[0.03] px-3 py-2 text-slate-200">
                <span className="flex items-center gap-2">
                  <QrCode className="h-3.5 w-3.5 text-amber-300" />
                  Samsung My Files
                </span>
                <span className="text-[11px] text-slate-400">Direct</span>
              </div>
              <div className="flex items-center justify-between rounded-xl border border-white/10 bg-white/[0.03] px-3 py-2 text-slate-200">
                <span className="flex items-center gap-2">
                  <AudioLines className="h-3.5 w-3.5 text-indigo-300" />
                  Phone Mic / Audio
                </span>
                <span className="font-mono text-[11px] text-indigo-300">
                  12ms RTT
                </span>
              </div>
            </div>
          </div>
        </div>
      </motion.div>
    </section>
  );
}
