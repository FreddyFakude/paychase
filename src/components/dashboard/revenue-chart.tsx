
import { Card, CardHeader } from "@/components/ui/card";
import { formatZAR, formatZARCompact } from "@/lib/format";
import type { MonthlyRevenue } from "@/types/dashboard";

// A lightweight bar chart built with plain HTML and CSS.
export function RevenueChart({
  data,
}: {
  data: MonthlyRevenue[];
}) {
  const totalInvoiced = data.reduce(
    (sum, item) => sum + item.invoicedCents,
    0
  );

  const totalReceived = data.reduce(
    (sum, item) => sum + item.receivedCents,
    0
  );

  const highest = Math.max(
    0,
    ...data.flatMap((item) => [
      item.invoicedCents,
      item.receivedCents,
    ])
  );

  // Avoid division by zero when there are no financial records.
  const step = 2_500_000;
  const top =
    highest > 0
      ? Math.ceil(highest / step) * step
      : step;

  const ticks = [
    top,
    (top / 5) * 4,
    (top / 5) * 3,
    (top / 5) * 2,
    top / 5,
    0,
  ];

  const hasData = data.length > 0;

  return (
    <Card>
      <CardHeader
        title="Revenue overview"
        description="Invoiced versus payments received, last 6 months"
        action={
          <div className="hidden items-center gap-4 text-xs text-muted sm:flex">
            <span className="flex items-center gap-1.5">
              <span className="size-2.5 rounded-sm bg-navy" />
              Invoiced
            </span>

            <span className="flex items-center gap-1.5">
              <span className="size-2.5 rounded-sm bg-brand" />
              Received
            </span>
          </div>
        }
      />

      <div className="px-5 pb-5 pt-4">
        {hasData ? (
          <>
            <div className="flex gap-3">
              <div className="flex h-56 w-10 shrink-0 flex-col justify-between text-right text-[11px] text-muted tabular-nums sm:h-64">
                {ticks.map((tick) => (
                  <span
                    key={tick}
                    className="-translate-y-1.5 leading-none first:translate-y-0 last:translate-y-0"
                  >
                    {formatZARCompact(tick)}
                  </span>
                ))}
              </div>

              <div className="relative h-56 min-w-0 flex-1 sm:h-64">
                <div
                  className="absolute inset-0 flex flex-col justify-between"
                  aria-hidden="true"
                >
                  {ticks.map((tick) => (
                    <div
                      key={tick}
                      className="border-t border-dashed border-line"
                    />
                  ))}
                </div>

                <div
                  className="absolute inset-0 grid"
                  style={{
                    gridTemplateColumns: `repeat(${data.length}, minmax(0, 1fr))`,
                  }}
                  role="img"
                  aria-label="Bar chart of monthly invoiced and received amounts"
                >
                  {data.map((item) => (
                    <div
                      key={item.month}
                      className="flex items-end justify-center gap-1 sm:gap-1.5"
                    >
                      <div
                        className="w-3 rounded-t bg-navy sm:w-5"
                        style={{
                          height: `${(item.invoicedCents / top) * 100}%`,
                        }}
                        title={`${item.month} invoiced: ${formatZAR(item.invoicedCents)}`}
                      />

                      <div
                        className="w-3 rounded-t bg-brand sm:w-5"
                        style={{
                          height: `${(item.receivedCents / top) * 100}%`,
                        }}
                        title={`${item.month} received: ${formatZAR(item.receivedCents)}`}
                      />
                    </div>
                  ))}
                </div>
              </div>
            </div>

            <div
              className="ml-[52px] mt-2 grid text-center text-xs text-muted"
              style={{
                gridTemplateColumns: `repeat(${data.length}, minmax(0, 1fr))`,
              }}
            >
              {data.map((item) => (
                <span key={item.month}>{item.month}</span>
              ))}
            </div>

            {highest === 0 && (
              <p className="mt-4 text-center text-xs text-muted">
                No revenue activity has been recorded for this period.
              </p>
            )}
          </>
        ) : (
          <div className="flex h-56 items-center justify-center rounded-lg border border-dashed border-line bg-surface/50 px-4 text-center sm:h-64">
            <div>
              <p className="text-sm font-medium text-ink">
                No revenue data available yet
              </p>
              <p className="mt-1 text-xs text-muted">
                Invoices and recorded payments will appear here once
                the financial modules are connected.
              </p>
            </div>
          </div>
        )}

        <div className="mt-5 grid grid-cols-2 gap-4 border-t border-line pt-4">
          <div>
            <p className="text-xs text-muted">Total invoiced</p>
            <p className="mt-0.5 text-lg font-semibold text-navy tabular-nums">
              {formatZAR(totalInvoiced)}
            </p>
          </div>

          <div>
            <p className="text-xs text-muted">Total received</p>
            <p className="mt-0.5 text-lg font-semibold text-brand-deep tabular-nums">
              {formatZAR(totalReceived)}
            </p>
          </div>
        </div>
      </div>
    </Card>
  );
}
