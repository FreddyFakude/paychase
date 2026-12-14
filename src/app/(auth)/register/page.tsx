
"use client";

import { useState, type FormEvent } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Loader2, MailCheck } from "lucide-react";

import { createClient } from "@/lib/supabase/client";
import {
  AuthAlert,
  AuthShell,
  FieldError,
  authButtonClass,
  authInputClass,
} from "@/components/auth/AuthShell";
import { PasswordInput } from "@/components/auth/PasswordInput";
import {
  PasswordStrength,
  evaluatePassword,
} from "@/components/auth/PasswordStrength";

const ONBOARDING_PATH = "/onboarding/business";
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

type Errors = {
  fullName?: string;
  email?: string;
  password?: string;
  confirm?: string;
  acknowledgement?: string;
};

export default function RegisterPage() {
  const router = useRouter();

  const [fullName, setFullName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confirm, setConfirm] = useState("");
  const [acknowledgement, setAcknowledgement] = useState(false);

  const [errors, setErrors] = useState<Errors>({});
  const [formError, setFormError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [sentTo, setSentTo] = useState<string | null>(null);

  async function handleSubmit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setFormError(null);

    const next: Errors = {};

    if (fullName.trim().length < 2) {
      next.fullName = "Enter your full name.";
    }

    if (!email.trim()) {
      next.email = "Enter your email address.";
    } else if (!EMAIL_PATTERN.test(email.trim())) {
      next.email = "Enter a valid email address.";
    }

    if (!password) {
      next.password = "Create a password.";
    } else if (!evaluatePassword(password).acceptable) {
      next.password =
        "Use at least 8 characters and meet at least 3 of the 4 requirements.";
    }

    if (confirm !== password) {
      next.confirm = "Passwords do not match.";
    }

    if (!acknowledgement) {
      next.acknowledgement =
        "Please confirm that you understand PayChase is in pre-launch testing.";
    }

    setErrors(next);

    if (Object.keys(next).length > 0) return;

    setLoading(true);

    try {
      const supabase = createClient();

      const { data, error } = await supabase.auth.signUp({
        email: email.trim(),
        password,
        options: {
          data: {
            full_name: fullName.trim(),
          },
          emailRedirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent(
            ONBOARDING_PATH
          )}`,
        },
      });

      if (error) {
        const message = error.message.toLowerCase();

        if (message.includes("rate limit")) {
          setFormError(
            "Too many attempts. Please wait a few minutes and try again."
          );
        } else if (message.includes("password")) {
          setFormError(
            "Your password was rejected. Please choose a stronger password."
          );
        } else {
          setFormError(
            "We couldn't create your account. Please check your details and try again."
          );
        }

        setLoading(false);
        return;
      }

      if (data.session) {
        router.replace(ONBOARDING_PATH);
        router.refresh();
        return;
      }

      setSentTo(email.trim());
      setLoading(false);
    } catch {
      setFormError(
        "Something went wrong. Check your internet connection and try again."
      );
      setLoading(false);
    }
  }

  if (sentTo) {
    return (
      <AuthShell
        title="Check your email"
        subtitle="One more step before setting up your business."
        footer={
          <Link
            href="/login"
            className="font-semibold text-[#3985E8] hover:underline"
          >
            Back to sign in
          </Link>
        }
      >
        <div className="text-center">
          <span className="mx-auto flex h-12 w-12 items-center justify-center rounded-full bg-[#16A36A]/10">
            <MailCheck
              className="h-6 w-6 text-[#16A36A]"
              aria-hidden="true"
            />
          </span>

          <p className="mt-4 text-sm leading-6 text-slate-600">
            We sent a confirmation link to{" "}
            <span className="font-semibold text-[#142B50]">{sentTo}</span>.
            Open the email and click the link to confirm your account.
          </p>

          <p className="mt-3 text-xs text-slate-500">
            After confirming your email, you'll be able to set up your
            business. Check your spam folder if you cannot find the email.
          </p>
        </div>
      </AuthShell>
    );
  }

  return (
    <AuthShell
      title="Create your account"
      subtitle="Start quoting and getting paid with PayChase."
      footer={
        <>
          Already have an account?{" "}
          <Link
            href="/login"
            className="font-semibold text-[#3985E8] hover:underline"
          >
            Sign in
          </Link>
        </>
      }
    >
      <form onSubmit={handleSubmit} noValidate className="space-y-5">
        {formError && <AuthAlert message={formError} />}

        <div>
          <label
            htmlFor="fullName"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            Full name
          </label>

          <input
            id="fullName"
            name="fullName"
            type="text"
            autoComplete="name"
            placeholder="Your full name"
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
            disabled={loading}
            aria-invalid={!!errors.fullName}
            aria-describedby={
              errors.fullName ? "fullName-error" : undefined
            }
            className={authInputClass}
          />

          <FieldError
            id="fullName-error"
            message={errors.fullName}
          />
        </div>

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
            aria-invalid={!!errors.email}
            aria-describedby={errors.email ? "email-error" : undefined}
            className={authInputClass}
          />

          <FieldError id="email-error" message={errors.email} />
        </div>

        <div>
          <label
            htmlFor="password"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            Password
          </label>

          <PasswordInput
            id="password"
            name="password"
            autoComplete="new-password"
            placeholder="Create a password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            disabled={loading}
            aria-invalid={!!errors.password}
            aria-describedby={
              errors.password ? "password-error" : undefined
            }
            className={authInputClass}
          />

          <FieldError
            id="password-error"
            message={errors.password}
          />

          <PasswordStrength password={password} />
        </div>

        <div>
          <label
            htmlFor="confirm"
            className="mb-1.5 block text-sm font-medium text-slate-700"
          >
            Confirm password
          </label>

          <PasswordInput
            id="confirm"
            name="confirm"
            autoComplete="new-password"
            placeholder="Enter your password again"
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            disabled={loading}
            aria-invalid={!!errors.confirm}
            aria-describedby={
              errors.confirm ? "confirm-error" : undefined
            }
            className={authInputClass}
          />

          <FieldError
            id="confirm-error"
            message={errors.confirm}
          />
        </div>

        <div>
          <label className="flex items-start gap-3 text-sm leading-5 text-slate-600">
            <input
              type="checkbox"
              checked={acknowledgement}
              onChange={(e) => setAcknowledgement(e.target.checked)}
              disabled={loading}
              aria-invalid={!!errors.acknowledgement}
              aria-describedby={
                errors.acknowledgement
                  ? "acknowledgement-error"
                  : undefined
              }
              className="mt-0.5 h-4 w-4 shrink-0 rounded border-slate-300 accent-[#16A36A]"
            />

            <span>
              I understand that PayChase is currently in pre-launch testing
              and its Terms of Service and Privacy Policy are still being
              finalized.
            </span>
          </label>

          <FieldError
            id="acknowledgement-error"
            message={errors.acknowledgement}
          />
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
              Creating account...
            </>
          ) : (
            "Create account"
          )}
        </button>
      </form>
    </AuthShell>
  );
}
