"use client";

import { motion } from "framer-motion";
import { ArrowUpRight, Sparkles } from "lucide-react";

export function Navbar() {
  return (
    <motion.header
      initial={{ y: -20, opacity: 0 }}
      animate={{ y: 0, opacity: 1 }}
      transition={{ duration: 0.45, ease: "easeOut" }}
      className="sticky top-4 z-50 mx-auto w-full max-w-6xl px-4"
    >
      <nav className="flex items-center justify-between rounded-2xl border border-white/10 bg-[#0b1222]/80 px-4 py-2.5 shadow-[0_8px_32px_rgba(0,0,0,0.45)] backdrop-blur-xl">
        <a href="#" className="flex items-center gap-3 group">
          <div className="relative h-9 w-9 overflow-hidden rounded-xl border border-cyan-400/30 bg-slate-900 shadow-inner">
            <img
              src="/assets/icon.png"
              alt="DexBridge"
              className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-110"
            />
          </div>
          <div className="flex flex-col">
            <span className="text-sm font-semibold tracking-tight text-white">
              DexBridge
            </span>
            <span className="text-[11px] font-medium text-cyan-300/80">
              macOS × Galaxy Continuity
            </span>
          </div>
        </a>

        <div className="hidden items-center gap-6 text-sm text-slate-300 md:flex">
          <a href="#features" className="transition hover:text-white">
            Capabilities
          </a>
          <a href="#architecture" className="transition hover:text-white">
            Channels
          </a>
          <a href="#quickstart" className="transition hover:text-white">
            Quick Start
          </a>
        </div>

        <div className="flex items-center gap-2.5">
          <span className="hidden items-center gap-1.5 rounded-full border border-emerald-400/25 bg-emerald-500/10 px-2.5 py-1 text-xs font-medium text-emerald-300 sm:inline-flex">
            <span className="h-1.5 w-1.5 rounded-full bg-emerald-400 animate-pulse" />
            One UI 8 Ready
          </span>
          <a
            href="#quickstart"
            className="inline-flex items-center gap-1.5 rounded-xl bg-gradient-to-r from-cyan-400 to-blue-500 px-3.5 py-1.5 text-xs font-semibold text-slate-950 shadow-[0_0_20px_rgba(34,211,238,0.3)] transition hover:brightness-110"
          >
            <Sparkles className="h-3.5 w-3.5" />
            Get Started
            <ArrowUpRight className="h-3.5 w-3.5" />
          </a>
        </div>
      </nav>
    </motion.header>
  );
}
