
"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import {
  Bell,
  ChevronDown,
  ChevronsUpDown,
  LogOut,
  Menu,
  Plus,
  Search,
} from "lucide-react";

import { notifications } from "@/lib/sample-data";
import { initials } from "@/lib/format";
import { createClient } from "@/lib/supabase/client";

type TopbarProps = {
  onMenuClick: () => void;
  businessName: string;
};

const dotColours = {
  green: "bg-brand",
  blue: "bg-accent",
  red: "bg-danger",
} as const;

export function Topbar({
  onMenuClick,
  businessName,
}: TopbarProps) {
  const router = useRouter();

  const [notificationsOpen, setNotificationsOpen] = useState(false);
  const [accountOpen, setAccountOpen] = useState(false);
  const [signingOut, setSigningOut] = useState(false);

  const [userName, setUserName] = useState("Your account");
  const [userRole, setUserRole] = useState("Business member");

  useEffect(() => {
    let active = true;

    async function loadUserDetails() {
      try {
        const supabase = createClient();

        const {
          data: { user },
          error: userError,
        } = await supabase.auth.getUser();

        if (userError) {
          throw userError;
        }

        if (!user) {
          if (active) {
            setUserName("Your account");
            setUserRole("Business member");
          }
          return;
        }

        const { data: profile, error: profileError } =
          await supabase
            .from("profiles")
            .select("full_name")
            .eq("id", user.id)
            .maybeSingle();

        if (profileError) {
          console.error(
            "[PayChase] Profile retrieval failed:",
            profileError
          );
        }

        const metadataName =
          user.user_metadata?.full_name ||
          user.user_metadata?.name;

        const emailName = user.email
          ? user.email.split("@")[0]
          : "Your account";

        const name =
          profile?.full_name?.trim() ||
          (typeof metadataName === "string"
            ? metadataName.trim()
            : "") ||
          emailName;

        const { data: membership, error: membershipError } =
          await supabase
            .from("business_memberships")
            .select("role")
            .eq("user_id", user.id)
            .limit(1)
            .maybeSingle();

        if (membershipError) {
          console.error(
            "[PayChase] Membership role retrieval failed:",
            membershipError
          );
        }

        const roleLabels: Record<string, string> = {
          owner: "Business owner",
          admin: "Administrator",
          staff: "Staff member",
        };

        const role =
          membership?.role &&
          roleLabels[membership.role.toLowerCase()]
            ? roleLabels[membership.role.toLowerCase()]
            : "Business member";

        if (active) {
          setUserName(name);
          setUserRole(role);
        }
      } catch (error) {
        console.error(
          "[PayChase] User details retrieval failed:",
          error
        );
      }
    }

    loadUserDetails();

    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    if (!notificationsOpen && !accountOpen) return;

    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setNotificationsOpen(false);
        setAccountOpen(false);
      }
    };

    window.addEventListener("keydown", onKeyDown);

    return () => window.removeEventListener("keydown", onKeyDown);
  }, [notificationsOpen, accountOpen]);

  async function handleSignOut() {
    if (signingOut) return;

    setSigningOut(true);

    try {
      const supabase = createClient();

      const { error } = await supabase.auth.signOut();

      if (error) {
        console.error("[PayChase] Sign-out failed:", error);
        setSigningOut(false);
        return;
      }

      router.replace("/login");
      router.refresh();
    } catch (error) {
      console.error("[PayChase] Sign-out failed:", error);
      setSigningOut(false);
    }
  }

  return (
    <header className="sticky top-0 z-30 flex h-16 items-center gap-3 border-b border-line bg-white/85 px-4 backdrop-blur sm:px-6 lg:px-8">
      <button
        type="button"
        onClick={onMenuClick}
        aria-label="Open menu"
        className="-ml-1.5 rounded-md p-2 text-navy hover:bg-surface lg:hidden"
      >
        <Menu className="size-5" />
      </button>

      <button
        type="button"
        className="hidden items-center gap-2 rounded-lg border border-line px-3 py-1.5 text-sm font-medium text-navy hover:bg-surface xl:flex"
      >
        <span className="max-w-44 truncate">
          {businessName}
        </span>
        <ChevronsUpDown className="size-4 text-muted" />
      </button>

      <div className="relative hidden max-w-md flex-1 md:block">
        <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted" />
        <input
          type="search"
          placeholder="Search customers, quotes, invoices"
          aria-label="Search"
          className="h-9 w-full rounded-lg border border-line bg-surface pl-9 pr-3 text-sm text-ink placeholder:text-muted focus:border-accent focus:bg-white focus:outline-none"
        />
      </div>

      <div className="ml-auto flex items-center gap-1.5 sm:gap-2">
        <button
          type="button"
          aria-label="Search"
          className="rounded-md p-2 text-navy hover:bg-surface md:hidden"
        >
          <Search className="size-5" />
        </button>

        <Link
          href="/quotes"
          className="hidden h-9 items-center gap-1.5 rounded-lg bg-brand px-3.5 text-sm font-medium text-white shadow-sm transition-colors hover:bg-brand-deep sm:flex"
        >
          <Plus className="size-4" />
          New quote
        </Link>

        <div className="relative">
          <button
            type="button"
            onClick={() =>
              setNotificationsOpen((value) => !value)
            }
            aria-label="Notifications"
            aria-expanded={notificationsOpen}
            className="relative rounded-md p-2 text-navy hover:bg-surface"
          >
            <Bell className="size-5" />
            <span className="absolute right-1.5 top-1.5 size-2 rounded-full bg-danger ring-2 ring-white" />
          </button>

          {notificationsOpen ? (
            <>
              <div
                className="fixed inset-0 z-40"
                onClick={() => setNotificationsOpen(false)}
                aria-hidden="true"
              />

              <div className="absolute right-0 top-12 z-50 w-80 max-w-[calc(100vw-2rem)] overflow-hidden rounded-xl border border-line bg-white shadow-xl">
                <div className="border-b border-line px-4 py-3">
                  <p className="text-sm font-semibold text-navy">
                    Notifications
                  </p>
                </div>

                <ul>
                  {notifications.map((item) => (
                    <li
                      key={item.id}
                      className="flex gap-3 border-b border-line px-4 py-3 last:border-b-0"
                    >
                      <span
                        className={`mt-1.5 size-2 shrink-0 rounded-full ${dotColours[item.tone]}`}
                      />

                      <div className="min-w-0">
                        <p className="text-sm font-medium text-ink">
                          {item.title}
                        </p>

                        <p className="text-sm text-muted">
                          {item.detail}
                        </p>

                        <p className="mt-0.5 text-xs text-muted">
                          {item.time}
                        </p>
                      </div>
                    </li>
                  ))}
                </ul>
              </div>
            </>
          ) : null}
        </div>

        <div className="relative">
          <button
            type="button"
            onClick={() => setAccountOpen((value) => !value)}
            aria-label="Account menu"
            aria-expanded={accountOpen}
            className="flex items-center gap-2 rounded-lg p-1 pr-2 hover:bg-surface"
          >
            <span className="flex size-8 items-center justify-center rounded-full bg-navy text-xs font-semibold text-white">
              {initials(userName)}
            </span>

            <span className="hidden text-left sm:block">
              <span className="block text-sm font-medium leading-tight text-ink">
                {userName}
              </span>

              <span className="block text-xs leading-tight text-muted">
                {userRole}
              </span>
            </span>

            <ChevronDown className="hidden size-4 text-muted sm:block" />
          </button>

          {accountOpen ? (
            <>
              <div
                className="fixed inset-0 z-40"
                onClick={() => setAccountOpen(false)}
                aria-hidden="true"
              />

              <div className="absolute right-0 top-12 z-50 w-56 overflow-hidden rounded-xl border border-line bg-white py-1 shadow-xl">
                <button
                  type="button"
                  onClick={handleSignOut}
                  disabled={signingOut}
                  className="flex w-full items-center gap-3 px-4 py-3 text-left text-sm font-medium text-red-600 transition hover:bg-red-50 disabled:cursor-not-allowed disabled:opacity-60"
                >
                  <LogOut className="size-4" />

                  {signingOut ? "Signing out..." : "Sign out"}
                </button>
              </div>
            </>
          ) : null}
        </div>
      </div>
    </header>
  );
}
