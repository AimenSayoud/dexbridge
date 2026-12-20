"use client";

import { useState } from "react";
import { motion } from "framer-motion";
import { Check, Copy, Terminal } from "lucide-react";
import { QUICK_START_TABS } from "@/lib/dexbridge-data";

export function QuickStart() {
  const [activeTab, setActiveTab] = useState(QUICK_START_TABS[0].id);
  const [copiedCmd, setCopiedCmd] = useState<string | null>(null);

  const currentTab =
    QUICK_START_TABS.find((t) => t.id === activeTab) ?? QUICK_START_TABS[0];

  const handleCopy = async (cmd: string) => {
    try {
      await navigator.clipboard.writeText(cmd);
      setCopiedCmd(cmd);
      setTimeout(() => setCopiedCmd(null), 1600);
    } catch {
      // Clipboard unavailable in restricted context
    }
  };

  return (
    <section id="quickstart" className="mx-auto w-full max-w-6xl px-4 py-14 pb-24">
      <div className="rounded-3xl border border-white/10 bg-gradient-to-b from-[#0b1222]/95 to-[#070b14]/95 p-6 shadow-2xl sm:p-10">
        <div className="flex flex-col justify-between gap-4 border-b border-white/10 pb-6 md:flex-row md:items-center">
          <div>
            <span className="inline-flex items-center gap-1.5 text-xs font-semibold tracking-wider text-cyan-300 uppercase">
              <Terminal className="h-3.5 w-3.5" />
              Quick Start
            </span>
            <h2 className="mt-2 text-2xl font-bold text-white sm:text-3xl">
              Up and running in minutes
            </h2>
          </div>

          <div className="inline-flex flex-wrap gap-1 rounded-2xl border border-white/10 bg-[#050811] p-1">
            {QUICK_START_TABS.map((tab) => {
              const selected = tab.id === activeTab;
              return (
                <button
                  key={tab.id}
                  type="button"
                  onClick={() => setActiveTab(tab.id)}
                  className={`relative rounded-xl px-3.5 py-2 text-xs font-semibold transition ${
                    selected
                      ? "text-slate-950"
                      : "text-slate-300 hover:text-white"
                  }`}
                >
                  {selected && (
                    <motion.span
                      layoutId="quickstart-tab-pill"
                      transition={{ type: "spring", stiffness: 420, damping: 32 }}
                      className="absolute inset-0 rounded-xl bg-cyan-300"
                    />
                  )}
                  <span className="relative z-10">{tab.label}</span>
                </button>
              );
            })}
          </div>
        </div>

        <div className="mt-6 grid gap-4 md:grid-cols-3">
          {currentTab.steps.map((step, i) => {
            const copied = copiedCmd === step.command;
            return (
              <div
                key={step.title}
                className="flex flex-col justify-between rounded-2xl border border-white/10 bg-[#050811]/85 p-5"
              >
                <div>
                  <div className="flex items-center gap-2.5">
                    <span className="flex h-6 w-6 items-center justify-center rounded-full bg-cyan-400/15 font-mono text-xs font-bold text-cyan-300">
                      {i + 1}
                    </span>
                    <h3 className="text-sm font-semibold text-white">
                      {step.title}
                    </h3>
                  </div>
                  <p className="mt-2.5 text-xs leading-relaxed text-slate-400">
                    {step.note}
                  </p>
                </div>

                <div className="mt-4 flex items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#0b1222] px-3 py-2">
                  <code className="truncate font-mono text-[11px] text-cyan-200">
                    {step.command}
                  </code>
                  <button
                    type="button"
                    onClick={() => handleCopy(step.command)}
                    aria-label={`Copy ${step.title}`}
                    className="shrink-0 rounded-lg border border-white/10 bg-white/5 p-1.5 text-slate-300 transition hover:bg-white/10 hover:text-white"
                  >
                    {copied ? (
                      <Check className="h-3.5 w-3.5 text-emerald-300" />
                    ) : (
                      <Copy className="h-3.5 w-3.5" />
                    )}
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
