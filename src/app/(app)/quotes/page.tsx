import type { Metadata } from "next";
import { connection } from "next/server";
import { redirect } from "next/navigation";
import { FileText, Plus, CalendarDays } from "lucide-react";

import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = {
  title: "Quotes",
};

export const instant = false;

type QuoteRecord = {
  id: string;
  quote_number: string;
  revision_number: number;
  status: string;
  issue_date: string;
  valid_until: string | null;
  customer_name_snapshot: string;
  total_cents: number | string;
  currency_code: string;
  created_at: string;
};

const statusStyles: Record<string, string> = {
  draft: "bg-slate-100 text-slate-700",
  sent: "bg-blue-50 text-blue-700",
  viewed: "bg-indigo-50 text-indigo-700",
  change_requested: "bg-amber-50 text-amber-800",
  approved: "bg-emerald-50 text-emerald-700",
  declined: "bg-red-50 text-red-700",
  expired: "bg-slate-100 text-slate-600",
  cancelled: "bg-slate-100 text-slate-600",
  converted: "bg-purple-50 text-purple-700",
};

function formatStatus(status: string): string {
  return status
    .split("_")
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(" ");
}

function formatDate(value: string | null): string {
  if (!value) return "Not set";

  const parts = value.split("-").map(Number);
  if (parts.length !== 3 || parts.some(Number.isNaN)) return value;

  const [year, month, day] = parts;
  const date = new Date(Date.UTC(year, month - 1, day, 12));

  return new Intl.DateTimeFormat("en-ZA", {
    day: "numeric",
    month: "short",
    year: "numeric",
    timeZone: "Africa/Johannesburg",
  }).format(date);
}

function formatAmount(
  amountInCents: number | string,
  currencyCode: string
): string {
  const amount = Number(amountInCents);
  const currency = /^[A-Z]{3}$/.test(currencyCode) ? currencyCode : "ZAR";

  if (!Number.isFinite(amount)) return "Amount unavailable";

  try {
    return new Intl.NumberFormat("en-ZA", {
      style: "currency",
      currency,
    }).format(amount / 100);
  } catch {
    return `${currency} ${(amount / 100).toFixed(2)}`;
  }
}

export default async function QuotesPage() {
  await connection();

  const supabase = await createClient();

  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();

  if (authError || !user) {
    redirect("/login");
  }

  const { data: membership, error: membershipError } = await supabase
    .from("business_memberships")
    .select("business_id")
    .eq("user_id", user.id)
    .limit(1)
    .maybeSingle();

  if (membershipError) {
    console.error("[PayChase] Quotes membership lookup failed:", membershipError);
    throw new Error("Unable to load your business details.");
  }

  if (!membership) {
    redirect("/onboarding/business");
  }

  const { data, error } = await supabase
    .from("quotes")
    .select(
      [
        "id",
        "quote_number",
        "revision_number",
        "status",
        "issue_date",
        "valid_until",
        "customer_name_snapshot",
        "total_cents",
        "currency_code",
        "created_at",
      ].join(", ")
    )
    .eq("business_id", membership.business_id)
    .order("created_at", { ascending: false });

  if (error) {
    console.error("[PayChase] Quotes retrieval failed:", error);
    throw new Error("Unable to load quotations. Please try again.");
  }

  const quotes = (data ?? []) as unknown as QuoteRecord[];
  const draftCount = quotes.filter((quote) => quote.status === "draft").length;
  const awaitingResponseCount = quotes.filter((quote) =>
    ["sent", "viewed", "change_requested"].includes(quote.status)
  ).length;

  return (
    <main className="mx-auto w-full max-w-7xl space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <div className="flex items-center gap-2 text-sm text-slate-500">
            <FileText className="h-4 w-4" />
            <span>Business management</span>
          </div>
          <h1 className="mt-2 text-2xl font-bold tracking-tight text-navy">
            Quotes
          </h1>
          <p className="mt-1 text-sm text-slate-600">
            Create and manage quotations for your customers.
          </p>
        </div>

        <div className="inline-flex items-center gap-2 self-start rounded-lg bg-slate-100 px-3 py-2 text-sm font-medium text-slate-500">
          <Plus className="h-4 w-4" />
          <span>Creating quotes is coming next</span>
        </div>
      </div>

      <div className="grid gap-4 sm:grid-cols-3">
        <section className="rounded-xl border border-slate-200 bg-white p-5">
          <p className="text-sm font-medium text-slate-500">Total quotations</p>
          <p className="mt-2 text-2xl font-semibold text-navy">{quotes.length}</p>
        </section>
        <section className="rounded-xl border border-slate-200 bg-white p-5">
          <p className="text-sm font-medium text-slate-500">Drafts</p>
          <p className="mt-2 text-2xl font-semibold text-navy">{draftCount}</p>
        </section>
        <section className="rounded-xl border border-slate-200 bg-white p-5">
          <p className="text-sm font-medium text-slate-500">Awaiting response</p>
          <p className="mt-2 text-2xl font-semibold text-navy">
            {awaitingResponseCount}
          </p>
        </section>
      </div>

      <section className="overflow-hidden rounded-xl border border-slate-200 bg-white">
        <div className="border-b border-slate-200 px-5 py-4">
          <h2 className="font-semibold text-navy">All quotations</h2>
          <p className="mt-1 text-sm text-slate-500">
            Your latest quotations appear first.
          </p>
        </div>

        {quotes.length === 0 ? (
          <div className="flex flex-col items-center px-6 py-16 text-center">
            <div className="flex h-12 w-12 items-center justify-center rounded-full bg-slate-100 text-slate-500">
              <FileText className="h-6 w-6" />
            </div>
            <h3 className="mt-4 font-semibold text-navy">
              No quotations yet
            </h3>
            <p className="mt-1 max-w-md text-sm leading-6 text-slate-500">
              Once you create your first quotation, it will appear here with
              its customer, amount and current status.
            </p>
          </div>
        ) : (
          <>
            <div className="hidden overflow-x-auto md:block">
              <table className="w-full text-left text-sm">
                <thead className="bg-slate-50 text-xs uppercase tracking-wide text-slate-500">
                  <tr>
                    <th className="px-5 py-3 font-medium">Quotation</th>
                    <th className="px-5 py-3 font-medium">Customer</th>
                    <th className="px-5 py-3 font-medium">Issue date</th>
                    <th className="px-5 py-3 font-medium">Valid until</th>
                    <th className="px-5 py-3 text-right font-medium">Total</th>
                    <th className="px-5 py-3 font-medium">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {quotes.map((quote) => (
                    <tr key={quote.id} className="hover:bg-slate-50/70">
                      <td className="whitespace-nowrap px-5 py-4">
                        <span className="font-semibold text-navy">
                          {quote.quote_number}
                        </span>
                        {quote.revision_number > 1 && (
                          <span className="ml-2 text-xs text-slate-500">
                            Rev. {quote.revision_number}
                          </span>
                        )}
                      </td>
                      <td className="px-5 py-4 font-medium text-slate-700">
                        {quote.customer_name_snapshot}
                      </td>
                      <td className="whitespace-nowrap px-5 py-4 text-slate-600">
                        {formatDate(quote.issue_date)}
                      </td>
                      <td className="whitespace-nowrap px-5 py-4 text-slate-600">
                        {formatDate(quote.valid_until)}
                      </td>
                      <td className="whitespace-nowrap px-5 py-4 text-right font-semibold text-navy">
                        {formatAmount(quote.total_cents, quote.currency_code)}
                      </td>
                      <td className="whitespace-nowrap px-5 py-4">
                        <span
                          className={`inline-flex rounded-full px-2.5 py-1 text-xs font-medium ${
                            statusStyles[quote.status] ??
                            "bg-slate-100 text-slate-700"
                          }`}
                        >
                          {formatStatus(quote.status)}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>

            <div className="divide-y divide-slate-100 md:hidden">
              {quotes.map((quote) => (
                <article key={quote.id} className="space-y-3 p-5">
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <p className="font-semibold text-navy">
                        {quote.quote_number}
                        {quote.revision_number > 1 && (
                          <span className="ml-2 text-xs font-normal text-slate-500">
                            Rev. {quote.revision_number}
                          </span>
                        )}
                      </p>
                      <p className="mt-1 text-sm text-slate-600">
                        {quote.customer_name_snapshot}
                      </p>
                    </div>
                    <span
                      className={`shrink-0 rounded-full px-2.5 py-1 text-xs font-medium ${
                        statusStyles[quote.status] ??
                        "bg-slate-100 text-slate-700"
                      }`}
                    >
                      {formatStatus(quote.status)}
                    </span>
                  </div>
                  <div className="flex flex-wrap items-center justify-between gap-3 text-sm">
                    <span className="inline-flex items-center gap-1.5 text-slate-500">
                      <CalendarDays className="h-4 w-4" />
                      {formatDate(quote.issue_date)}
                    </span>
                    <span className="font-semibold text-navy">
                      {formatAmount(quote.total_cents, quote.currency_code)}
                    </span>
                  </div>
                  <p className="text-xs text-slate-500">
                    Valid until: {formatDate(quote.valid_until)}
                  </p>
                </article>
              ))}
            </div>
          </>
        )}
      </section>
    </main>
  );
}
