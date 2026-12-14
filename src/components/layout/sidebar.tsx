
"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { X } from "lucide-react";

import { Logo } from "@/components/brand/logo";
import { initials } from "@/lib/format";
import {
  isActivePath,
  mainNav,
  secondaryNav,
  type NavItem,
} from "./nav-items";

type SidebarProps = {
  open: boolean;
  onClose: () => void;
  businessName?: string;
};

function NavLink({
  item,
  active,
  onClick,
}: {
  item: NavItem;
  active: boolean;
  onClick: () => void;
}) {
  const Icon = item.icon;

  return (
    <Link
      href={item.href}
      onClick={onClick}
      aria-current={active ? "page" : undefined}
      className={`group relative flex items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
        active
          ? "bg-white/10 text-white"
          : "text-white/70 hover:bg-white/5 hover:text-white"
      }`}
    >
      {active ? (
        <span
          className="absolute inset-y-2 -left-3 w-1 rounded-r-full bg-brand"
          aria-hidden="true"
        />
      ) : null}

      <Icon
        className={`size-[18px] ${
          active
            ? "text-brand"
            : "text-white/60 group-hover:text-white"
        }`}
      />

      {item.label}
    </Link>
  );
}

export function Sidebar({
  open,
  onClose,
  businessName = "Your business",
}: SidebarProps) {
  const pathname = usePathname();

  return (
    <>
      <div
        className={`fixed inset-0 z-40 bg-navy-deep/60 backdrop-blur-sm transition-opacity lg:hidden ${
          open
            ? "opacity-100"
            : "pointer-events-none opacity-0"
        }`}
        onClick={onClose}
        aria-hidden="true"
      />

      <aside
        aria-label="Main navigation"
        className={`fixed inset-y-0 left-0 z-50 flex w-72 flex-col bg-navy text-white transition-[transform,visibility] duration-200 lg:visible lg:w-64 lg:translate-x-0 ${
          open
            ? "visible translate-x-0"
            : "invisible -translate-x-full"
        }`}
      >
        <div className="flex h-16 items-center justify-between px-6">
          <Logo tone="light" />

          <button
            type="button"
            onClick={onClose}
            aria-label="Close menu"
            className="rounded-md p-1.5 text-white/70 hover:bg-white/10 hover:text-white lg:hidden"
          >
            <X className="size-5" />
          </button>
        </div>

        <nav className="flex-1 space-y-1 overflow-y-auto px-6 pt-4">
          {mainNav.map((item) => (
            <NavLink
              key={item.href}
              item={item}
              active={isActivePath(pathname, item.href)}
              onClick={onClose}
            />
          ))}

          <div className="my-4 border-t border-white/10" />

          {secondaryNav.map((item) => (
            <NavLink
              key={item.href}
              item={item}
              active={isActivePath(pathname, item.href)}
              onClick={onClose}
            />
          ))}
        </nav>

        <div className="m-4 flex items-center gap-3 rounded-xl bg-white/5 p-3">
          <span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-brand text-xs font-semibold text-white">
            {initials(businessName)}
          </span>

          <div className="min-w-0">
            <p className="truncate text-sm font-medium text-white">
              {businessName}
            </p>

            <p className="truncate text-xs text-white/60">
              Business account
            </p>
          </div>
        </div>
      </aside>
    </>
  );
}
