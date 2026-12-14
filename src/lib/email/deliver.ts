
import "server-only";

import { createHash } from "node:crypto";

import { createAdminClient } from "@/lib/supabase/admin";
import { sendPayChaseEmail } from "@/lib/email/resend";
import {
  finishEmailAttempt,
  startEmailAttempt,
} from "@/lib/email/messages";

import type { SupabaseClient } from "@supabase/supabase-js";

type QueuedEmail = {
  id: string;
  business_id: string;
  email_type: string;
  recipient_email: string;
  cc_email: string | null;
  reply_to_email: string | null;
  sender_name_snapshot: string | null;
  subject: string;
  rendered_html_body: string | null;
  rendered_text_body: string | null;
  rendered_at: string | null;
  attachment_storage_path: string | null;
  attachment_file_name: string | null;
  attachment_sha256: string | null;
  idempotency_key: string;
  scheduled_at: string;
  status: string;
  provider: string;
};

type EmailDeliveryResult = {
  emailMessageId: string;
  provider: "resend";
  providerMessageId: string;
  status: "sent";
};

function getEmailDatabaseClient(): SupabaseClient<any> {
  return createAdminClient() as SupabaseClient<any>;
}

function requireEnvironment(): void {
  if (!process.env.RESEND_API_KEY) {
    throw new Error("Missing RESEND_API_KEY.");
  }

  if (!process.env.PAYCHASE_EMAIL_FROM) {
    throw new Error("Missing PAYCHASE_EMAIL_FROM.");
  }
}

function validateStoragePath(
  message: QueuedEmail
): string {
  const path = message.attachment_storage_path;
  const fileName = message.attachment_file_name;

  if (!path || !fileName) {
    throw new Error("The email attachment information is incomplete.");
  }

  const parts = path.split("/");

  if (
    parts.length < 3 ||
    parts[0] !== message.business_id ||
    parts[1] !== message.id ||
    parts.some((part) => !part || part === "." || part === "..")
  ) {
    throw new Error("The email attachment storage path is invalid.");
  }

  if (/[\r\n]/.test(fileName)) {
    throw new Error("The email attachment filename is invalid.");
  }

  return path;
}

async function loadPdfAttachment(
  message: QueuedEmail
): Promise<{
  filename: string;
  content: Buffer;
  contentType: string;
} | undefined> {
  const requiresPdf =
    message.email_type === "quote" ||
    message.email_type === "invoice";

  const hasAnyAttachmentField =
    Boolean(message.attachment_storage_path) ||
    Boolean(message.attachment_file_name) ||
    Boolean(message.attachment_sha256);

  if (!hasAnyAttachmentField && !requiresPdf) {
    return undefined;
  }

  if (
    !message.attachment_storage_path ||
    !message.attachment_file_name ||
    !message.attachment_sha256
  ) {
    throw new Error("The saved email attachment details are incomplete.");
  }

  if (!/^[0-9a-f]{64}$/.test(message.attachment_sha256)) {
    throw new Error("The saved attachment SHA-256 hash is invalid.");
  }

  const storagePath = validateStoragePath(message);

  const supabase = getEmailDatabaseClient();

  const { data, error } = await supabase.storage
    .from("paychase-email-attachments")
    .download(storagePath);

  if (error) {
    throw new Error(
      `Unable to download the email PDF: ${error.message}`
    );
  }

  if (!data) {
    throw new Error("The email PDF could not be found in storage.");
  }

  const content = Buffer.from(await data.arrayBuffer());

  if (content.length === 0) {
    throw new Error("The saved email PDF is empty.");
  }

  if (content.subarray(0, 5).toString("ascii") !== "%PDF-") {
    throw new Error("The saved email attachment is not a valid PDF.");
  }

  const actualHash = createHash("sha256")
    .update(content)
    .digest("hex");

  if (actualHash !== message.attachment_sha256) {
    throw new Error("The email PDF failed its SHA-256 integrity check.");
  }

  return {
    filename: message.attachment_file_name,
    content,
    contentType: "application/pdf",
  };
}

/**
 * Delivers one queued email through Resend.
 *
 * This function does not create email records or render email content.
 * The email must already be queued and have a saved rendered snapshot.
 *
 * Unknown provider outcomes are not automatically retried.
 */
export async function deliverQueuedEmail(
  emailMessageId: string
): Promise<EmailDeliveryResult> {
  if (!emailMessageId.trim()) {
    throw new Error("Email message ID is required.");
  }

  requireEnvironment();

  const supabase = getEmailDatabaseClient();

  const { data, error } = await supabase
    .from("email_messages")
    .select(
      [
        "id",
        "business_id",
        "email_type",
        "recipient_email",
        "cc_email",
        "reply_to_email",
        "sender_name_snapshot",
        "subject",
        "rendered_html_body",
        "rendered_text_body",
        "rendered_at",
        "attachment_storage_path",
        "attachment_file_name",
        "attachment_sha256",
        "idempotency_key",
        "scheduled_at",
        "status",
        "provider",
      ].join(", ")
    )
    .eq("id", emailMessageId)
    .maybeSingle();

  if (error) {
    throw new Error(
      `Unable to retrieve queued email: ${error.message}`
    );
  }

  if (!data) {
    throw new Error("The email record could not be found.");
  }

  const message = data as unknown as QueuedEmail;

  if (message.status !== "queued") {
    throw new Error(
      `This email cannot be delivered because its status is "${message.status}".`
    );
  }

  if (message.provider !== "resend") {
    throw new Error(
      `Unsupported email provider: "${message.provider}".`
    );
  }

  if (
    message.email_type !== "quote" &&
    message.email_type !== "invoice" &&
    message.email_type !== "payment_reminder"
  ) {
    throw new Error("This email type is not supported for delivery.");
  }

  if (!message.recipient_email?.trim()) {
    throw new Error("The queued email has no recipient address.");
  }

  if (!message.subject?.trim()) {
    throw new Error("The queued email has no subject.");
  }

  if (
    !message.rendered_at ||
    !message.rendered_html_body?.trim() ||
    !message.rendered_text_body?.trim()
  ) {
    throw new Error(
      "The email must have a saved HTML and text snapshot before delivery."
    );
  }

  if (!message.idempotency_key?.trim()) {
    throw new Error("The queued email has no idempotency key.");
  }

  const scheduledTime = new Date(message.scheduled_at);

  if (Number.isNaN(scheduledTime.getTime())) {
    throw new Error("The email has an invalid scheduled date.");
  }

  if (scheduledTime.getTime() > Date.now()) {
    throw new Error("This email is not scheduled to be sent yet.");
  }

  // Download and verify the attachment before starting the attempt.
  const attachment = await loadPdfAttachment(message);

  // This conditional status update prevents two workers from sending
  // the same queued record at the same time.
  const attemptNumber = await startEmailAttempt(message.id);

  let providerMessageId: string;

  try {
    const result = await sendPayChaseEmail({
      to: message.recipient_email,
      cc: message.cc_email ?? undefined,
      replyTo: message.reply_to_email ?? undefined,
      senderName: message.sender_name_snapshot ?? undefined,
      subject: message.subject,
      html: message.rendered_html_body,
      text: message.rendered_text_body,
      idempotencyKey: message.idempotency_key,
      ...(attachment ? { attachments: [attachment] } : {}),
    });

    providerMessageId = result.providerMessageId;
  } catch (error) {
    const failureReason =
      error instanceof Error
        ? error.message
        : "An unexpected error occurred during email delivery.";

    try {
      await finishEmailAttempt({
        emailMessageId: message.id,
        attemptNumber,
        outcome: {
          status: "unknown",
          failureCode: "PROVIDER_OUTCOME_UNKNOWN",
          failureReason,
        },
      });
    } catch (recordError) {
      const recordReason =
        recordError instanceof Error
          ? recordError.message
          : "Unable to record the uncertain delivery outcome.";

      throw new Error(
        `Email delivery outcome is unknown. Recording the result also failed: ${recordReason}`
      );
    }

    throw new Error(
      `Email delivery outcome is unknown. The email has been held for reconciliation and must not be resent automatically. Details: ${failureReason}`
    );
  }

  try {
    await finishEmailAttempt({
      emailMessageId: message.id,
      attemptNumber,
      outcome: {
        status: "accepted",
        providerMessageId,
      },
    });
  } catch (error) {
    const reason =
      error instanceof Error
        ? error.message
        : "Unable to save the provider acceptance result.";

    throw new Error(
      `Resend accepted the email, but PayChase could not record the result. Do not send this email again manually until it has been reconciled. Details: ${reason}`
    );
  }

  return {
    emailMessageId: message.id,
    provider: "resend",
    providerMessageId,
    status: "sent",
  };
}
