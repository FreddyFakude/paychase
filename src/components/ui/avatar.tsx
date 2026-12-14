import { initials } from "@/lib/format";

const palettes = [
  "bg-accent-soft text-accent-deep",
  "bg-brand-soft text-brand-deep",
  "bg-warn-soft text-warn-deep",
  "bg-navy/10 text-navy",
];

// Small round badge showing a person's or company's initials.
export function Avatar({ name }: { name: string }) {
  const index = name.length % palettes.length;
  return (
    <span
      className={`flex size-9 shrink-0 items-center justify-center rounded-full text-xs font-semibold ${palettes[index]}`}
      aria-hidden="true"
    >
      {initials(name)}
    </span>
  );
}
