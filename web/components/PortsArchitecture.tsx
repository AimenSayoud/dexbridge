"use client";

import { motion } from "framer-motion";
import { Network, ShieldCheck } from "lucide-react";
import { BridgeMode, CHANNELS } from "@/lib/dexbridge-data";

export function PortsArchitecture({ mode }: { mode: BridgeMode }) {
  return (
    <section id="architecture" className="mx-auto w-full max-w-6xl px-4 py-14">
      <div className="mb-8 flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
        <div>
          <span className="inline-flex items-center gap-1.5 text-xs font-semibold tracking-wider text-emerald-300 uppercase">
            <Network className="h-3.5 w-3.5" />
            Hybrid Transport Stack
          </span>
          <h2 className="mt-2 text-2xl font-bold tracking-tight text-white sm:text-4xl">
            6 specialized channels, zero guesswork
          </h2>
        </div>
        <div className="inline-flex items-center gap-2 rounded-xl border border-emerald-400/20 bg-emerald-500/10 px-3 py-1.5 text-xs text-emerald-200">
          <ShieldCheck className="h-4 w-4 text-emerald-300" />
          Bearer-token protected local HTTP &amp; scoped WebDAV
        </div>
      </div>

      <div className="overflow-hidden rounded-3xl border border-white/10 bg-[#09101f]/85 backdrop-blur-xl">
        <div className="grid grid-cols-12 border-b border-white/10 bg-white/[0.03] px-5 py-3.5 text-xs font-semibold tracking-wider text-slate-400 uppercase">
          <div className="col-span-3 sm:col-span-2">Port</div>
          <div className="col-span-5 sm:col-span-3">Channel</div>
          <div className="hidden sm:col-span-5 sm:block">Responsibility</div>
          <div className="col-span-4 text-right sm:col-span-2">No-ADB?</div>
        </div>

        <div className="divide-y divide-white/5">
          {CHANNELS.map((row, idx) => {
            const active = row.modes.includes(mode);
            return (
              <motion.div
                key={row.port}
                initial={{ opacity: 0, x: -8 }}
                whileInView={{ opacity: 1, x: 0 }}
                viewport={{ once: true }}
                transition={{ duration: 0.25, delay: idx * 0.04 }}
                className={`grid grid-cols-12 items-center px-5 py-4 text-sm transition-opacity ${
                  active ? "opacity-100" : "opacity-35"
                }`}
              >
                <div className="col-span-3 sm:col-span-2">
                  <span className="rounded-lg border border-cyan-400/25 bg-cyan-500/10 px-2.5 py-1 font-mono text-xs font-semibold text-cyan-200">
                    {row.port}
                  </span>
                </div>
                <div className="col-span-5 sm:col-span-3">
                  <div className="font-medium text-white">{row.name}</div>
                  <div className="font-mono text-[11px] text-slate-400">
                    {row.protocol}
                  </div>
                </div>
                <div className="hidden text-xs leading-relaxed text-slate-300 sm:col-span-5 sm:block">
                  {row.purpose}
                </div>
                <div className="col-span-4 text-right sm:col-span-2">
                  {row.noAdb ? (
                    <span className="inline-flex rounded-full border border-emerald-400/30 bg-emerald-500/15 px-2.5 py-0.5 text-xs font-medium text-emerald-300">
                      Yes · Wi-Fi
                    </span>
                  ) : (
                    <span className="inline-flex rounded-full border border-amber-400/30 bg-amber-500/10 px-2.5 py-0.5 text-xs font-medium text-amber-200">
                      ADB / USB
                    </span>
                  )}
                </div>
              </motion.div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
