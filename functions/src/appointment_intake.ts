import {HttpsError} from "firebase-functions/v2/https";

export function boundedText(value: unknown, label: string, max: number, {required = false}: {required?: boolean} = {}): string {
  if (typeof value !== "string") {
    if (required) throw new HttpsError("invalid-argument", `${label} is required.`);
    return "";
  }
  const text = value.trim();
  if (required && !text) throw new HttpsError("invalid-argument", `${label} is required.`);
  if (text.length > max) throw new HttpsError("invalid-argument", `${label} is too long.`);
  return text;
}

export function appointmentEmail(value: unknown): string {
  const email = boundedText(value, "Email", 254);
  if (email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
    throw new HttpsError("invalid-argument", "Enter a valid email address.");
  }
  return email;
}

export function appointmentPhone(value: unknown): string {
  const phone = boundedText(value, "Contact number", 32);
  if (phone && !/^[+()\-\s0-9]{7,32}$/.test(phone)) {
    throw new HttpsError("invalid-argument", "Enter a valid contact number.");
  }
  return phone;
}

function firstNonEmptyString(...values: unknown[]): string {
  for (const value of values) {
    if (typeof value === "string" && value.trim()) return value.trim();
  }
  return "";
}

function isEmployeePopulationRole(source: Record<string, unknown>): boolean {
  const role = firstNonEmptyString(
    source.populationRole,
    source.declaredRole,
    source.role,
  ).toLowerCase().replace(/[\s_-]+/g, "");
  return role === "teaching" || role === "faculty" || role === "teachingpersonnel" ||
    role === "nonteaching" || role === "staff" || role === "nonteachingpersonnel";
}

export function resolveAppointmentCourse(
  source: Record<string, unknown>,
  inputCourse: unknown,
): string {
  const profileCourse = boundedText(source.course, "Course", 160);
  const submittedCourse = boundedText(inputCourse, "Course", 160);
  // Teaching and non-teaching users provide a free-text course/department/office.
  if (isEmployeePopulationRole(source)) {
    return submittedCourse || profileCourse;
  }
  // Student profiles are authoritative for their assigned course.
  return profileCourse || submittedCourse;
}

export function resolveAppointmentDepartment(
  source: Record<string, unknown>,
  inputDepartment: unknown,
): string {
  const profileDepartment = boundedText(source.department, "Department", 160);
  const profileSector = boundedText(source.sector, "Department", 160);
  const submittedDepartment = boundedText(inputDepartment, "Department", 160);
  return profileDepartment || profileSector || submittedDepartment;
}
