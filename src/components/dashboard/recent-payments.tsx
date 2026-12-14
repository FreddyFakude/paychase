
import Link from "next/link";
import { ArrowDownLeft } from "lucide-react";
import { Card, CardHeader } from "@/components/ui/card";
import { formatZAR } from "@/lib/format";
import type { PaymentSummary } from "@/types/dashboard";

export function RecentPayments({ payments }: { payments: PaymentSummary[] }) {
  return (
    <Card>
      <CardHeader
        title="Recent payments"
        description="Money received from customers"
        action={
          <Link
            href="/payments"
            className="text-sm font-medium text-accent-deep hover:underline"
          >
            View all
          </Link>
        }
      />

      {payments.length > 0 ? (
        <ul className="mt-3 divide-y divide-line">
          {payments.map((payment) => (
            <li
              key={payment.id}
              className="flex items-center gap-3 px-5 py-3"
            >
              <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-brand-soft text-brand-deep">
                <ArrowDownLeft className="size-4" />
              </span>

              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-medium text-ink">
                  {payment.customer}
                </p>

                <p className="truncate text-xs text-muted">
                  {payment.kind} · {payment.method} · {payment.invoiceNumber}
                </p>
              </div>

              <div className="shrink-0 text-right">
                <p className="text-sm font-semibold text-brand-deep tabular-nums">
                  +{formatZAR(payment.amountCents, { showCents: true })}
                </p>

                <p className="text-xs text-muted">{payment.date}</p>
              </div>
            </li>
          ))}
        </ul>
      ) : (
        <div className="px-5 py-10 text-center">
          <p className="text-sm font-medium text-ink">
            No payments recorded yet
          </p>

          <p className="mt-1 text-xs text-muted">
            Payments received from customers will appear here once recorded.
          </p>

          <Link
            href="/payments"
            className="mt-4 inline-flex text-sm font-semibold text-accent-deep hover:underline"
          >
            View payments
          </Link>
        </div>
      )}
    </Card>
  );
}
