
import "server-only";

import { Resend } from "resend";

type SendEmailOptions = {
  to: string;
  cc?: string;
  replyTo?: string;
  senderName?: string;
  subject: string;
  html: string;
  text: string;
  idempotencyKey: string;
  attachments?: Array<{
    filename: string;
    content: Buffer | string;
    contentType?: string;
  }>;
};

type SendEmailResult = {
  provider: "resend";
  providerMessageId: string;
};

let resendClient: Resend | null = null;

function getResendClient(): Resend {
  const apiKey = process.env.RESEND_API_KEY;

  if (!apiKey) {
    throw new Error("Missing RESEND_API_KEY.");
  }

  if (!resendClient) {
    resendClient = new Resend(apiKey);
  }

  return resendClient;
}

function getSender(senderName?: string): string {
  const configuredSender = process.env.PAYCHASE_EMAIL_FROM;

  if (!configuredSender) {
    throw new Error("Missing PAYCHASE_EMAIL_FROM.");
  }

  if (!senderName?.trim()) {
    return configuredSender;
  }

  const emailMatch = configuredSender.match(/<([^<>]+)>/);
  const emailAddress = emailMatch?.[1]?.trim() ?? configuredSender.trim();

  if (!emailAddress || /[\r\n]/.test(emailAddress)) {
    throw new Error("PAYCHASE_EMAIL_FROM is not a valid sender address.");
  }

  const safeName = senderName
    .replace(/[\r\n"]/g, " ")
    .trim();

  if (!safeName) {
    return configuredSender;
  }

  return `${safeName} <${emailAddress}>`;
}

export async function sendPayChaseEmail(
  options: SendEmailOptions
): Promise<SendEmailResult> {
  const {
    to,
    cc,
    replyTo,
    senderName,
    subject,
    html,
    text,
    idempotencyKey,
    attachments,
  } = options;

  if (!to.trim()) {
    throw new Error("An email recipient is required.");
  }

  if (!subject.trim()) {
    throw new Error("An email subject is required.");
  }

  if (!html.trim() || !text.trim()) {
    throw new Error("Both HTML and text email content are required.");
  }

  if (!idempotencyKey.trim()) {
    throw new Error("An email idempotency key is required.");
  }

  if (idempotencyKey.length > 256) {
    throw new Error(
      "The email idempotency key cannot exceed 256 characters."
    );
  }

  const resend = getResendClient();

  const { data, error } = await resend.emails.send(
    {
      from: getSender(senderName),
      to,
      ...(cc ? { cc } : {}),
      ...(replyTo ? { replyTo } : {}),
      subject,
      html,
      text,
      ...(attachments?.length ? { attachments } : {}),
    },
    {
      idempotencyKey,
    }
  );

  if (error) {
    throw new Error(`Resend email failed: ${error.message}`);
  }

  if (!data?.id) {
    throw new Error("Resend did not return an email message ID.");
  }

  return {
    provider: "resend",
    providerMessageId: data.id,
  };
}
