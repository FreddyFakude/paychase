
"use client";

import { useState, type ReactNode } from "react";

import { MobileNav } from "./mobile-nav";
import { Sidebar } from "./sidebar";
import { Topbar } from "./topbar";

type AppShellProps = {
  children: ReactNode;
  businessName: string;
};

export function AppShell({
  children,
  businessName,
}: AppShellProps) {
  const [menuOpen, setMenuOpen] = useState(false);

  return (
    <div className="min-h-screen">
      <Sidebar
        open={menuOpen}
        onClose={() => setMenuOpen(false)}
        businessName={businessName}
      />

      <div className="lg:pl-64">
        <Topbar
          onMenuClick={() => setMenuOpen(true)}
          businessName={businessName}
        />

        <main className="px-4 py-6 pb-24 sm:px-6 lg:px-8 lg:pb-10">
          <div className="mx-auto max-w-7xl">
            {children}
          </div>
        </main>
      </div>

      <MobileNav onMoreClick={() => setMenuOpen(true)} />
    </div>
  );
}
