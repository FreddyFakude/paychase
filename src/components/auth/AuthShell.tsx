
import type { ReactNode } from "react";
import Link from "next/link";

type AuthShellProps = {
  title: string;
  subtitle?: string;
  children: ReactNode;
  footer?: ReactNode;
};

export const authInputClass =
  "w-full rounded-lg border border-slate-200 bg-white px-4 py-3 text-sm text-[#142B50] outline-none transition placeholder:text-slate-400 focus:border-[#3985E8] focus:ring-2 focus:ring-[#3985E8]/15 disabled:cursor-not-allowed disabled:bg-slate-50";

export const authButtonClass =
  "flex w-full items-center justify-center gap-2 rounded-lg bg-[#142B50] px-4 py-3 text-sm font-semibold text-white transition hover:bg-[#1d3b69] focus:outline-none focus:ring-2 focus:ring-[#3985E8] focus:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60";

export function Logo() {
  return (
    <Link href="/login" className="inline-flex items-center gap-2">
      <span className="flex h-9 w-9 items-center justify-center rounded-lg bg-[#16A36A] text-lg font-bold text-white">
        P
      </span>
      <span className="text-xl font-bold tracking-tight text-[#142B50]">
        PayChase
      </span>
    </Link>
  );
}

export function AuthAlert({ message }: { message: string }) {
  return (
    <div
      role="alert"
      className="rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-700"
    >
      {message}
    </div>
  );
}

export function FieldError({
  id,
  message,
}: {
  id: string;
  message?: string;
}) {
  if (!message) return null;

  return (
    <p id={id} className="mt-1.5 text-xs text-red-600">
      {message}
    </p>
  );
}

export function AuthShell({
  title,
  subtitle,
  children,
  footer,
}: AuthShellProps) {
  return (
    <main className="min-h-screen bg-slate-50">
      <div className="grid min-h-screen lg:grid-cols-2">
        <section className="hidden bg-[#142B50] px-12 py-16 text-white lg:flex lg:flex-col lg:justify-between">
          <Logo />

          <div className="mx-auto max-w-lg">
            <p className="text-sm font-semibold uppercase tracking-[0.2em] text-emerald-300">
              Built for South African contractors
            </p>

            <h1 className="mt-5 text-4xl font-bold leading-tight">
              Take control of your business.
              <span className="text-emerald-300">
                {" "}Get paid with confidence.
              </span>
            </h1>

            <p className="mt-6 text-base leading-7 text-slate-300">
              Manage customers, quotations, jobs, invoices and payments in
              one place with PayChase.
            </p>

            <div className="mt-10 grid grid-cols-2 gap-4 text-sm">
              {[
                "Create quotations",
                "Manage jobs",
                "Send invoices",
                "Track payments",
              ].map((item) => (
                <div
                  key={item}
                  className="rounded-xl border border-white/10 bg-white/5 p-4"
                >
                  <span className="text-emerald-300">✓</span>
                  <span className="ml-2 text-slate-200">{item}</span>
                </div>
              ))}
            </div>
          </div>

          <p className="text-xs text-slate-400">
            PayChase · Quote. Manage. Invoice. Get Paid.
          </p>
        </section>

        <section className="flex items-center justify-center px-5 py-10 sm:px-8">
          <div className="w-full max-w-md">
            <div className="mb-8 lg:hidden">
              <Logo />
            </div>

            <div className="rounded-2xl border border-slate-100 bg-white p-6 shadow-sm sm:p-9">
              <h2 className="text-2xl font-bold tracking-tight text-[#142B50]">
                {title}
              </h2>

              {subtitle && (
                <p className="mt-2 text-sm leading-6 text-slate-500">
                  {subtitle}
                </p>
              )}

              <div className="mt-7">{children}</div>

              {footer && (
                <div className="mt-7 border-t border-slate-100 pt-6 text-center text-sm text-slate-500">
                  {footer}
                </div>
              )}
            </div>

            <p className="mt-6 text-center text-xs text-slate-400">
              © 2026 PayChase. All rights reserved.
            </p>
          </div>
        </section>
      </div>
    </main>
  );
}
