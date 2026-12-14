
import "server-only";

import type { SupabaseClient } from "@supabase/supabase-js";

import { createAdminClient } from "@/lib/supabase/admin";

export type EmailDocumentType =
  | "quote"
  | "invoice"
  | "payment_reminder";

type BaseEmailInput = {
  businessId: string;
  customerId: string;
  recipientEmail: string;
  ccEmail?: string | null;
  replyToEmail?: string | null;
  senderNameSnapshot?: string | null;
  subject: string;
  idempotencyKey: string;
  scheduledAt?: string;
  metadata?: Record<string, unknown>;
};

export type QueueEmailInput =
  | (BaseEmailInput & {
      emailType: "quote";
      quoteId: string;
      quotePublicLinkId: string;
      invoiceId?: never;
      invoicePublicLinkId?: never;
    })
  | (BaseEmailInput & {
      emailType: "invoice" | "payment_reminder";
      invoiceId: string;
      invoicePublicLinkId: string;
      quoteId?: never;
      quotePublicLinkId?: never;
    });

export type EmailMessageRecord = {
  id: string;
  status: string;
  attempt_count: number;
};

export type EmailAttemptOutcome =
  | {
      status: "accepted";
      providerMessageId: string;
    }
  | {
      status: "temporary_failure";
      failureCode?: string;
      failureReason: string;
    }
  | {
      status: "permanent_failure";
      failureCode?: string;
      failureReason: string;
    }
  | {
      status: "unknown";
      failureCode?: string;
      failureReason: string;
    };

/**
 * The project does not yet have generated Supabase database types.
 * This local type boundary allows this email module to work with the
 * existing database tables without changing other Supabase clients.
 */
function getEmailDatabaseClient(): SupabaseClient<any> {
  return createAdminClient() as SupabaseClient<any>;
}

function requireValue(value: string, label: string): void {
  if (!value.trim()) {
    throw new Error(`${label} is required.`);
  }
}

/**
 * Creates a queued email record.
 *
 * The email is not sent by this function.
 */
export async function queueEmailMessage(
  input: QueueEmailInput
): Promise<EmailMessageRecord> {
  requireValue(input.businessId, "Business ID");
  requireValue(input.customerId, "Customer ID");
  requireValue(input.recipientEmail, "Recipient email");
  requireValue(input.subject, "Email subject");
  requireValue(input.idempotencyKey, "Idempotency key");

  const supabase = getEmailDatabaseClient();

  const documentFields =
    input.emailType === "quote"
      ? {
          quote_id: input.quoteId,
          quote_public_link_id: input.quotePublicLinkId,
          invoice_id: null,
          invoice_public_link_id: null,
        }
      : {
          quote_id: null,
          quote_public_link_id: null,
          invoice_id: input.invoiceId,
          invoice_public_link_id: input.invoicePublicLinkId,
        };

  const { data, error } = await supabase
    .from("email_messages")
    .insert({
      business_id: input.businessId,
      customer_id: input.customerId,
      ...documentFields,
      email_type: input.emailType,
      recipient_email: input.recipientEmail.trim(),
      cc_email: input.ccEmail?.trim() || null,
      reply_to_email: input.replyToEmail?.trim() || null,
      sender_name_snapshot: input.senderNameSnapshot ?? null,
      subject: input.subject,
      idempotency_key: input.idempotencyKey,
      scheduled_at: input.scheduledAt ?? new Date().toISOString(),
      status: "queued",
      provider: "resend",
      is_transactional: true,
      metadata: input.metadata ?? {},
    })
    .select("id, status, attempt_count")
    .single();

  if (error) {
    throw new Error(
      `Unable to create email record: ${error.message}`
    );
  }

  if (!data) {
    throw new Error("Email record was not returned by Supabase.");
  }

  return data as EmailMessageRecord;
}

/**
 * Saves the final rendered email content.
 *
 * Quotations and invoices must include their PDF attachment snapshot.
 * Payment reminders do not require an attachment.
 */
export async function saveRenderedEmailSnapshot(input: {
  emailMessageId: string;
  html: string;
  text: string;
  attachment?: {
    storagePath: string;
    fileName: string;
    sha256: string;
  };
}): Promise<void> {
  requireValue(input.emailMessageId, "Email message ID");

  if (!input.html.trim() || !input.text.trim()) {
    throw new Error("Rendered HTML and text are required.");
  }

  const supabase = getEmailDatabaseClient();

  const { data: message, error: lookupError } = await supabase
    .from("email_messages")
    .select("id, email_type, business_id, rendered_at")
    .eq("id", input.emailMessageId)
    .maybeSingle();

  if (lookupError) {
    throw new Error(
      `Unable to retrieve email record: ${lookupError.message}`
    );
  }

  if (!message) {
    throw new Error("Email record could not be found.");
  }

  if (message.rendered_at) {
    throw new Error(
      "This email has already been rendered. Create a new email record to change its content."
    );
  }

  if (
    (message.email_type === "quote" ||
      message.email_type === "invoice") &&
    !input.attachment
  ) {
    throw new Error(
      "Quotation and invoice emails require a saved PDF attachment."
    );
  }

  if (input.attachment) {
    requireValue(
      input.attachment.storagePath,
      "Attachment storage path"
    );
    requireValue(
      input.attachment.fileName,
      "Attachment file name"
    );

    if (!/^[0-9a-f]{64}$/.test(input.attachment.sha256)) {
      throw new Error(
        "Attachment SHA-256 must be a 64-character lowercase hexadecimal hash."
      );
    }

    const expectedPrefix =
      `${message.business_id}/${message.id}/`;

    if (!input.attachment.storagePath.startsWith(expectedPrefix)) {
      throw new Error(
        "Attachment storage path does not match the email record."
      );
    }
  }

  const { error } = await supabase
    .from("email_messages")
    .update({
      rendered_html_body: input.html,
      rendered_text_body: input.text,
      rendered_at: new Date().toISOString(),
      attachment_storage_path:
        input.attachment?.storagePath ?? null,
      attachment_file_name:
        input.attachment?.fileName ?? null,
      attachment_sha256:
        input.attachment?.sha256 ?? null,
    })
    .eq("id", input.emailMessageId)
    .is("rendered_at", null);

  if (error) {
    throw new Error(
      `Unable to save rendered email: ${error.message}`
    );
  }
}

/**
 * Starts a single delivery attempt for a queued email.
 */
export async function startEmailAttempt(
  emailMessageId: string
): Promise<number> {
  requireValue(emailMessageId, "Email message ID");

  const supabase = getEmailDatabaseClient();

  const { data: message, error: lookupError } = await supabase
    .from("email_messages")
    .select("id, business_id, status, attempt_count, provider")
    .eq("id", emailMessageId)
    .maybeSingle();

  if (lookupError) {
    throw new Error(
      `Unable to retrieve email record: ${lookupError.message}`
    );
  }

  if (!message) {
    throw new Error("Email record could not be found.");
  }

  if (message.status !== "queued") {
    throw new Error(
      `Email cannot be sent because its current status is "${message.status}".`
    );
  }

  const attemptNumber = message.attempt_count + 1;

  const { data: updatedMessage, error: updateError } =
    await supabase
      .from("email_messages")
      .update({
        status: "sending",
        attempt_count: attemptNumber,
        next_attempt_at: null,
      })
      .eq("id", emailMessageId)
      .eq("status", "queued")
      .select("id")
      .maybeSingle();

  if (updateError) {
    throw new Error(
      `Unable to start email delivery: ${updateError.message}`
    );
  }

  if (!updatedMessage) {
    throw new Error(
      "Another process has already started this email."
    );
  }

  const { error: attemptError } = await supabase
    .from("email_attempts")
    .insert({
      business_id: message.business_id,
      email_message_id: emailMessageId,
      attempt_number: attemptNumber,
      provider: message.provider,
      status: "sending",
      attempted_at: new Date().toISOString(),
    });

  if (attemptError) {
    await supabase
      .from("email_messages")
      .update({
        status: "unknown",
        failure_reason:
          "Could not create the email attempt record. Manual reconciliation is required.",
        next_attempt_at: null,
      })
      .eq("id", emailMessageId)
      .eq("status", "sending");

    throw new Error(
      `Unable to record email attempt: ${attemptError.message}`
    );
  }

  return attemptNumber;
}

/**
 * Records the result returned by the email provider.
 */
export async function finishEmailAttempt(input: {
  emailMessageId: string;
  attemptNumber: number;
  outcome: EmailAttemptOutcome;
}): Promise<void> {
  requireValue(input.emailMessageId, "Email message ID");

  if (
    !Number.isInteger(input.attemptNumber) ||
    input.attemptNumber < 1
  ) {
    throw new Error("A valid attempt number is required.");
  }

  const supabase = getEmailDatabaseClient();
  const completedAt = new Date().toISOString();

  const { data: message, error: lookupError } = await supabase
    .from("email_messages")
    .select("id, status, provider")
    .eq("id", input.emailMessageId)
    .maybeSingle();

  if (lookupError) {
    throw new Error(
      `Unable to retrieve email record: ${lookupError.message}`
    );
  }

  if (!message || message.status !== "sending") {
    throw new Error(
      "Email is not currently in the sending state."
    );
  }

  const outcome = input.outcome;

  const attemptUpdate: Record<string, unknown> = {
    status: outcome.status,
    completed_at: completedAt,
  };

  const messageUpdate: Record<string, unknown> = {
    updated_at: completedAt,
    next_attempt_at: null,
  };

  if (outcome.status === "accepted") {
    requireValue(
      outcome.providerMessageId,
      "Provider message ID"
    );

    attemptUpdate.provider_message_id =
      outcome.providerMessageId;

    messageUpdate.status = "sent";
    messageUpdate.provider_message_id =
      outcome.providerMessageId;
    messageUpdate.sent_at = completedAt;
    messageUpdate.failure_reason = null;
    messageUpdate.failed_at = null;
  } else {
    attemptUpdate.failure_code = outcome.failureCode ?? null;
    attemptUpdate.failure_reason = outcome.failureReason;
    attemptUpdate.is_temporary_failure =
      outcome.status === "temporary_failure";

    messageUpdate.status =
      outcome.status === "unknown" ? "unknown" : "failed";

    messageUpdate.failure_reason = outcome.failureReason;
    messageUpdate.failed_at = completedAt;
  }

  const { data: updatedAttempt, error: attemptError } =
    await supabase
      .from("email_attempts")
      .update(attemptUpdate)
      .eq("email_message_id", input.emailMessageId)
      .eq("attempt_number", input.attemptNumber)
      .eq("status", "sending")
      .select("id")
      .maybeSingle();

  if (attemptError) {
    throw new Error(
      `Unable to update email attempt: ${attemptError.message}`
    );
  }

  if (!updatedAttempt) {
    throw new Error(
      "The email attempt could not be found or has already been completed."
    );
  }

  const { error: messageError } = await supabase
    .from("email_messages")
    .update(messageUpdate)
    .eq("id", input.emailMessageId)
    .eq("status", "sending");

  if (messageError) {
    throw new Error(
      `Unable to update email message status: ${messageError.message}`
    );
  }
}
