type LogoProps = {
  tone?: "light" | "dark";
};

// Temporary PayChase logo (green tick mark + wordmark). Replace when final brand assets exist.
export function Logo({ tone = "light" }: LogoProps) {
  return (
    <span className="flex items-center gap-2.5">
      <span className="flex size-8 items-center justify-center rounded-lg bg-brand shadow-sm">
        <svg
          viewBox="0 0 24 24"
          className="size-5"
          fill="none"
          stroke="white"
          strokeWidth="2.6"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
        >
          <path d="M5 12.5l4.5 4.5L19 7.5" />
        </svg>
      </span>
      <span
        className={`text-lg font-semibold tracking-tight ${
          tone === "light" ? "text-white" : "text-navy"
        }`}
      >
        PayChase
      </span>
    </span>
  );
}
