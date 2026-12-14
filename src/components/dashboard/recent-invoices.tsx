
import Link from "next/link";
import { Card, CardHeader } from "@/components/ui/card";
import { InvoiceStatusBadge } from "@/components/ui/status-badge";
import { balanceCents, formatZAR } from "@/lib/format";
import type { InvoiceSummary } from "@/types/dashboard";

export function RecentInvoices({ invoices }: { invoices: InvoiceSummary[] }) {
  return (
    <Card>
      <CardHeader
        title="Recent invoices"
        description="What has been billed and what is still owed"
        action={
          <Link
            href="/invoices"
            className="text-sm font-medium text-accent-deep hover:underline"
          >
            View all
          </Link>
        }
      />

      {invoices.length > 0 ? (
        <>
          {/* Table for tablets and desktops */}
          <div className="mt-3 hidden overflow-x-auto sm:block">
            <table className="w-full text-left text-sm">
              <thead>
                <tr className="border-y border-line bg-surface text-xs font-medium uppercase tracking-wide text-muted">
                  <th scope="col" className="px-5 py-2.5">Invoice</th>
                  <th scope="col" className="px-3 py-2.5">Customer</th>
                  <th scope="col" className="px-3 py-2.5">Due</th>
                  <th scope="col" className="px-3 py-2.5 text-right">Total</th>
                  <th scope="col" className="px-3 py-2.5 text-right">Balance</th>
                  <th scope="col" className="px-5 py-2.5">Status</th>
                </tr>
              </thead>

              <tbody className="divide-y divide-line">
                {invoices.map((invoice) => {
                  const balance = balanceCents(
                    invoice.totalCents,
                    invoice.paidCents
                  );

                  return (
                    <tr key={invoice.id} className="hover:bg-surface/60">
                      <td className="whitespace-nowrap px-5 py-3 font-medium text-navy">
                        {invoice.number}
                      </td>

                      <td className="px-3 py-3 text-ink">
                        {invoice.customer}
                      </td>

                      <td className="whitespace-nowrap px-3 py-3 text-muted">
                        {invoice.dueDate}
                      </td>

                      <td className="whitespace-nowrap px-3 py-3 text-right tabular-nums text-ink">
                        {formatZAR(invoice.totalCents)}
                      </td>

                      <td
                        className={`whitespace-nowrap px-3 py-3 text-right font-medium tabular-nums ${
                          balance === 0 ? "text-muted" : "text-navy"
                        }`}
                      >
                        {formatZAR(balance)}
                      </td>

                      <td className="px-5 py-3">
                        <InvoiceStatusBadge status={invoice.status} />
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {/* Stacked list for phones */}
          <ul className="mt-3 divide-y divide-line border-t border-line sm:hidden">
            {invoices.map((invoice) => (
              <li key={invoice.id} className="px-5 py-3">
                <div className="flex items-start justify-between gap-3">
                  <div className="min-w-0">
                    <p className="truncate text-sm font-medium text-ink">
                      {invoice.customer}
                    </p>

                    <p className="text-xs text-muted">
                      {invoice.number} · due {invoice.dueDate}
                    </p>
                  </div>

                  <InvoiceStatusBadge status={invoice.status} />
                </div>

                <div className="mt-2 flex justify-between text-xs text-muted">
                  <span>
                    Total{" "}
                    <span className="font-medium text-ink tabular-nums">
                      {formatZAR(invoice.totalCents)}
                    </span>
                  </span>

                  <span>
                    Balance{" "}
                    <span className="font-semibold text-navy tabular-nums">
                      {formatZAR(
                        balanceCents(invoice.totalCents, invoice.paidCents)
                      )}
                    </span>
                  </span>
                </div>
              </li>
            ))}
          </ul>
        </>
      ) : (
        <div className="px-5 py-10 text-center">
          <p className="text-sm font-medium text-ink">
            No invoices yet
          </p>

          <p className="mt-1 text-xs text-muted">
            Your invoices and outstanding balances will appear here once you create them.
          </p>

          <Link
            href="/invoices"
            className="mt-4 inline-flex text-sm font-semibold text-accent-deep hover:underline"
          >
            View invoices
          </Link>
        </div>
      )}
    </Card>
  );
}
