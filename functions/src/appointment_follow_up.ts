import {HttpsError} from "firebase-functions/v2/https";
import {AppointmentSchedulingValidationError, validateAppointmentTimestamp} from "./appointment_scheduling";

/** Validates text that is safe to display to the appointment client. */
export function validateRescheduleReason(value: unknown): string {
  if (typeof value !== "string" || !value.trim()) {
    throw new HttpsError("invalid-argument", "Reschedule reason is required.");
  }
  const reason = value.trim();
  if (reason.length < 3) {
    throw new HttpsError(
      "invalid-argument",
      "Reschedule reason must contain at least 3 characters.",
    );
  }
  if (reason.length > 500) {
    throw new HttpsError("invalid-argument", "Reschedule reason is too long.");
  }
  return reason;
}

export function validateCompletionInput(input: {
  summary: unknown;
  offerFollowUp: unknown;
  followUpMessage?: unknown;
}): {summary: string; offerFollowUp: boolean; followUpMessage: string} {
  if (typeof input.summary !== "string" || input.summary.trim().length < 3) {
    throw new HttpsError("invalid-argument", "Session summary must contain at least 3 characters.");
  }
  const summary = input.summary.trim();
  if (summary.length > 2_000) {
    throw new HttpsError("invalid-argument", "Session summary is too long.");
  }
  const offerFollowUp = input.offerFollowUp === true;
  const followUpMessage = typeof input.followUpMessage === "string" ? input.followUpMessage.trim() : "";
  if (offerFollowUp && !followUpMessage) {
    throw new HttpsError("invalid-argument", "Client message is required when offering a follow-up.");
  }
  if (followUpMessage.length > 1_000) {
    throw new HttpsError("invalid-argument", "Client message is too long.");
  }
  return {summary, offerFollowUp, followUpMessage};
}

export function validateFollowUpOfferInput(input: {
  followUpMessage: unknown;
  followUpSuggestedAt: unknown;
  now?: Date;
}): {followUpMessage: string; scheduledMillis: number; scheduledTime: string} {
  const followUpMessage = typeof input.followUpMessage === "string" ? input.followUpMessage.trim() : "";
  if (!followUpMessage) {
    throw new HttpsError("invalid-argument", "Client message is required when offering a follow-up.");
  }
  if (followUpMessage.length > 1_000) {
    throw new HttpsError("invalid-argument", "Client message is too long.");
  }
  let validated: ReturnType<typeof validateAppointmentTimestamp>;
  try {
    validated = validateAppointmentTimestamp(
      input.followUpSuggestedAt,
      input.now?.getTime(),
    );
  } catch (error: unknown) {
    if (error instanceof AppointmentSchedulingValidationError) {
      throw new HttpsError("invalid-argument", error.message);
    }
    throw error;
  }
  return {
    followUpMessage,
    scheduledMillis: validated.millis,
    scheduledTime: validated.scheduledTime,
  };
}

export function isEligibleFollowUpParentStatus(value: unknown): boolean {
  // A follow-up is a post-session offer. A missed or expired appointment did
  // not have a completed counseling session, so it cannot be a follow-up parent.
  return String(value ?? "").trim().toLowerCase() === "completed";
}

/** Only an offered, completed session can create one linked follow-up appointment. */
export function canBookFollowUpFromParent(parent: Record<string, unknown>): boolean {
  return isEligibleFollowUpParentStatus(parent.status) &&
    parent.followUpRecommended === true &&
    String(parent.followUpStatus ?? "").trim().toLowerCase() === "offered" &&
    !String(parent.followUpAppointmentId ?? "").trim();
}
