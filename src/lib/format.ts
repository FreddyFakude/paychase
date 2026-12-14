// Money helpers. Amounts are whole cents (integers), never floating-point rands.
// We format by hand (not Intl) so the server and browser always print identical text.

const NBSP = " ";

export function formatZAR(cents: number, options: { showCents?: boolean } = {}): string {
  const { showCents = false } = options;
  const rounded = Math.round(cents);
  const negative = rounded < 0;
  const abs = Math.abs(rounded);
  const rands = Math.floor(abs / 100);
  const remainder = abs % 100;
  const grouped = rands.toString().replace(/\B(?=(\d{3})+(?!\d))/g, NBSP);
  const decimals = showCents ? `,${remainder.toString().padStart(2, "0")}` : "";
  return `${negative ? "-" : ""}R${NBSP}${grouped}${decimals}`;
}

// Short label for chart axes, e.g. 2500000 cents -> "R25k".
export function formatZARCompact(cents: number): string {
  const rands = cents / 100;
  if (rands === 0) return "R0";
  return `R${Math.round(rands / 1000)}k`;
}

// Outstanding balance = invoice total minus what has been paid (in cents).
export function balanceCents(totalCents: number, paidCents: number): number {
  return Math.max(totalCents - paidCents, 0);
}

export function initials(name: string): string {
  return name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? "")
    .join("");
}
