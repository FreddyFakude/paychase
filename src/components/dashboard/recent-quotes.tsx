
import Link from "next/link";
import { Card, CardHeader } from "@/components/ui/card";
import { QuoteStatusBadge } from "@/components/ui/status-badge";
import { Avatar } from "@/components/ui/avatar";
import { formatZAR } from "@/lib/format";
import type { QuoteSummary } from "@/types/dashboard";

export function RecentQuotes({ quotes }: { quotes: QuoteSummary[] }) {
  return (
    <Card>
      <CardHeader
        title="Recent quotations"
        description="Latest quotes and their approval status"
        action={
          <Link
            href="/quotes"
            className="text-sm font-medium text-accent-deep hover:underline"
          >
            View all
          </Link>
        }
      />

      {quotes.length > 0 ? (
        <ul className="mt-3 divide-y divide-line">
          {quotes.map((quote) => (
            <li
              key={quote.id}
              className="flex items-center gap-3 px-5 py-3"
            >
              <Avatar name={quote.customer} />

              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-medium text-ink">
                  {quote.customer}
                </p>

                <p className="truncate text-xs text-muted">
                  {quote.number} · {quote.title}
                </p>
              </div>

              <div className="shrink-0 text-right">
                <p className="text-sm font-semibold text-navy tabular-nums">
                  {formatZAR(quote.totalCents)}
                </p>

                <div className="mt-1 flex justify-end">
                  <QuoteStatusBadge status={quote.status} />
                </div>
              </div>
            </li>
          ))}
        </ul>
      ) : (
        <div className="px-5 py-10 text-center">
          <p className="text-sm font-medium text-ink">
            No quotations yet
          </p>

          <p className="mt-1 text-xs text-muted">
            Your recent quotations will appear here once you create them.
          </p>

          <Link
            href="/quotes"
            className="mt-4 inline-flex text-sm font-semibold text-accent-deep hover:underline"
          >
            Create your first quotation
          </Link>
        </div>
      )}
    </Card>
  );
}
