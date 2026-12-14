
import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { connection } from "next/server";
import { Plus, Receipt } from "lucide-react";

import { createClient } from "@/lib/supabase/server";

import { PageHeader } from "@/components/ui/page-header";
import { StatCards } from "@/components/dashboard/stat-cards";
import { RevenueChart } from "@/components/dashboard/revenue-chart";
import { RecentQuotes } from "@/components/dashboard/recent-quotes";
import { RecentInvoices } from "@/components/dashboard/recent-invoices";
import { RecentPayments } from "@/components/dashboard/recent-payments";
import { UpcomingJobs } from "@/components/dashboard/upcoming-jobs";

import type {
  DashboardStatCardData,
  MonthlyRevenue,
  QuoteSummary,
  InvoiceSummary,
  PaymentSummary,
  JobSummary,
} from "@/types/dashboard";

export const metadata: Metadata = {
  title: "Dashboard",
};

// Disable Instant prerendering for this authenticated dashboard.
export const instant = false;

export default async function DashboardPage() {
  await connection();

  const supabase = await createClient();

  // Verify the authenticated user.
  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    redirect("/login");
  }

  // Retrieve the user's profile.
  const { data: profile, error: profileError } = await supabase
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

  // Retrieve the user's business membership.
  const { data: membership, error: membershipError } =
    await supabase
      .from("business_memberships")
      .select("business_id")
      .eq("user_id", user.id)
      .limit(1)
      .maybeSingle();

  if (membershipError) {
    console.error(
      "[PayChase] Business membership retrieval failed:",
      membershipError
    );
  }

  // Retrieve the actual business name.
  let businessName = "Your business";

  if (membership?.business_id) {
    const { data: business, error: businessError } =
      await supabase
        .from("businesses")
        .select("name")
        .eq("id", membership.business_id)
        .maybeSingle();

    if (businessError) {
      console.error(
        "[PayChase] Business details retrieval failed:",
        businessError
      );
    }

    if (business?.name) {
      businessName = business.name;
    }
  }

  // Get the user's first name.
  const fullName =
    profile?.full_name?.trim() ||
    user.user_metadata?.full_name?.trim() ||
    user.email?.split("@")[0] ||
    "there";

  const firstName = fullName.split(/\s+/)[0];

  // Use South African local time for the dashboard date.
  const todayLabel = new Intl.DateTimeFormat("en-ZA", {
    weekday: "long",
    day: "numeric",
    month: "long",
    year: "numeric",
    timeZone: "Africa/Johannesburg",
  }).format(new Date());

  // Temporary summary cards.
  // Real financial calculations will be connected after the
  // invoices and payments database tables have been created.
  const stats: DashboardStatCardData[] = [
    {
      id: "revenue",
      label: "Revenue received this month",
      value: 0,
      valueType: "currency",
      hint: "Financial records not connected yet",
      tone: "green",
    },
    {
      id: "outstanding",
      label: "Outstanding balances",
      value: 0,
      valueType: "currency",
      hint: "Financial records not connected yet",
      tone: "navy",
    },
    {
      id: "paid",
      label: "Invoices paid this month",
      value: 0,
      valueType: "number",
      hint: "Financial records not connected yet",
      tone: "amber",
    },
    {
      id: "overdue",
      label: "Overdue balances",
      value: 0,
      valueType: "currency",
      hint: "Financial records not connected yet",
      tone: "red",
    },
  ];

  // Empty datasets prevent demo records from appearing.
  // These will be populated from Supabase later.
  const monthlyRevenue: MonthlyRevenue[] = [];
  const recentQuotes: QuoteSummary[] = [];
  const recentInvoices: InvoiceSummary[] = [];
  const recentPayments: PaymentSummary[] = [];
  const upcomingJobs: JobSummary[] = [];

  return (
    <div className="space-y-6">
      <PageHeader
        title={`Good day, ${firstName}`}
        description={`${todayLabel} · ${businessName} · Here is how your business is doing.`}
        actions={
          <div className="flex gap-2">
            <Link
              href="/invoices"
              className="flex h-9 items-center gap-1.5 rounded-lg border border-line bg-white px-3.5 text-sm font-medium text-navy shadow-card hover:bg-surface"
            >
              <Receipt className="size-4" />
              New invoice
            </Link>

            <Link
              href="/quotes"
              className="flex h-9 items-center gap-1.5 rounded-lg bg-brand px-3.5 text-sm font-medium text-white shadow-sm hover:bg-brand-deep"
            >
              <Plus className="size-4" />
              New quote
            </Link>
          </div>
        }
      />

      <StatCards stats={stats} />

      <div className="grid gap-6 xl:grid-cols-3">
        <div className="min-w-0 xl:col-span-2">
          <RevenueChart data={monthlyRevenue} />
        </div>

        <div className="min-w-0">
          <RecentQuotes quotes={recentQuotes} />
        </div>
      </div>

      <RecentInvoices invoices={recentInvoices} />

      <div className="grid gap-6 lg:grid-cols-2">
        <div className="min-w-0">
          <RecentPayments payments={recentPayments} />
        </div>

        <div className="min-w-0">
          <UpcomingJobs jobs={upcomingJobs} />
        </div>
      </div>

      <p className="pb-2 text-center text-xs text-muted">
        Your account and business information are connected.
        Financial dashboard figures will become available once
        the financial database modules are implemented.
      </p>
    </div>
  );
}
