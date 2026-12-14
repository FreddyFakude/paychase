
"use client";

import { Suspense, useState, type FormEvent } from "react";
import Link from "next/link";
import { useSearchParams } from "next/navigation";
import { ArrowLeft, Loader2, MailCheck } from "lucide-react";

import { createClient } from "@/lib/supabase/client";
import {
  AuthAlert,
  AuthShell,
  FieldError,
  authButtonClass,
  authInputClass,
} from "@/components/auth/AuthShell";

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const RESET_PASSWORD_PATH = "/reset-password";

function ForgotPasswordForm() {
  const searchParams = useSearchParams();

  const linkProblem = searchParams.get("error") === "link_expired";

  const [email, setEmail] = useState("");
  const [emailError, setEmailError] = useState<string | undefined>();
  const [formError, setFormError] = useState<string | null>(null);

  const [loading, setLoading] = useState(false);
  const [sent, setSent] = useState(false);

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();

    setFormError(null);

    if (!email.trim()) {
      setEmailError("Enter your email address.");
      return;
    }

    if (!EMAIL_PATTERN.test(email.trim())) {
      setEmailError("Enter a valid email address.");
      return;
    }

    setEmailError(undefined);
    setLoading(true);

    try {
      const supabase = createClient();

      const { error } = await supabase.auth.resetPasswordForEmail(
        email.trim(),
        {
          redirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent(
            RESET_PASSWORD_PATH
          )}`,
        }
      );

      if (error && error.message.toLowerCase().includes("rate limit")) {
        setFormError(
          "Too many requests. Please wait a few minutes and try again."
        );
        setLoading(false);
        return;
      }

      if (error) {
        setFormError(
          "We couldn't process your request. Please try again later."
        );
        setLoading(false);
        return;
      }

      setSent(true);
      setLoading(false);
    } catch {
      setFormError(
        "Something went wrong. Check your internet connection and try again."
      );

      setLoading(false);
    }
  }

  const backLink = (
    <Link
      href="/login"
      className="inline-flex items-center gap-1.5 font-semibold text-accent hover:underline"
    >
      <ArrowLeft className="h-4 w-4" aria-hidden="true" />
      Return to sign in
    </Link>
  );

  if (sent) {
    return (
      <AuthShell title="Check your email" footer={backLink}>
        <div className="text-center">
          <span className="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-brand/10">
            <MailCheck
              className="h-6 w-6 text-brand"
              aria-hidden="true"
            />
          </span>

          <p className="mt-4 text-sm leading-6 text-slate-600">
            If an account exists for{" "}
            <span className="font-semibold text-navy">
              {email.trim()}
            </span>
            , we've sent a password reset link.
          </p>

          <p className="mt-3 text-xs text-slate-500">
            Check your inbox and spam folder.
          </p>
        </div>
      </AuthShell>
    );
  }

  return (
    <AuthShell
      title="Reset your password"
      subtitle="Enter your email address and we'll send you a link to choose a new password."
      footer={backLink}
    >
      <form onSubmit={handleSubmit} noValidate className="space-y-5">
        {formError ? (
          <AuthAlert message={formError} />
        ) : linkProblem ? (
          <AuthAlert message="That reset link is invalid or has expired. Enter your email address to request a new one." />
        ) : null}

        <div>
          <label
            htmlFor="email"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            Email address
          </label>

          <input
            id="email"
            name="email"
            type="email"
            autoComplete="email"
            inputMode="email"
            placeholder="you@business.co.za"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            disabled={loading}
            aria-invalid={!!emailError}
            aria-describedby={emailError ? "email-error" : undefined}
            className={authInputClass}
          />

          <FieldError id="email-error" message={emailError} />
        </div>

        <button
          type="submit"
          disabled={loading}
          className={authButtonClass}
        >
          {loading ? (
            <>
              <Loader2
                className="h-4 w-4 animate-spin"
                aria-hidden="true"
              />
              Sending...
            </>
          ) : (
            "Send reset link"
          )}
        </button>
      </form>
    </AuthShell>
  );
}

export default function ForgotPasswordPage() {
  return (
    <Suspense fallback={null}>
      <ForgotPasswordForm />
    </Suspense>
  );
}
