import assert from "node:assert/strict";
import {test} from "node:test";
import {
  appointmentEmail,
  appointmentPhone,
  boundedText,
  resolveAppointmentCourse,
  resolveAppointmentDepartment,
} from "./appointment_intake";

test("appointment intake trims and bounds text", () => {
  assert.equal(boundedText("  concern  ", "Concern", 10, {required: true}), "concern");
  assert.throws(() => boundedText("x".repeat(11), "Concern", 10), /too long/);
});

test("appointment intake validates contact formats", () => {
  assert.equal(appointmentEmail("person@example.com"), "person@example.com");
  assert.equal(appointmentPhone("+63 912-345-6789"), "+63 912-345-6789");
  assert.throws(() => appointmentEmail("not-an-email"), /valid email/);
  assert.throws(() => appointmentPhone("abc"), /valid contact/);
});

test("student course stays profile-authoritative while employees keep free-text input", () => {
  assert.equal(
    resolveAppointmentCourse(
      {populationRole: "student", course: "BS Nursing"},
      "Other",
    ),
    "BS Nursing",
  );
  assert.equal(
    resolveAppointmentCourse(
      {populationRole: "student", course: ""},
      "BS Accountancy",
    ),
    "BS Accountancy",
  );
  assert.equal(
    resolveAppointmentCourse(
      {populationRole: "teaching", course: ""},
      "BS Civil Engineering Faculty",
    ),
    "BS Civil Engineering Faculty",
  );
  assert.equal(
    resolveAppointmentCourse(
      {populationRole: "", declaredRole: "teaching", course: "Old Value"},
      "College of Education",
    ),
    "College of Education",
  );
  assert.equal(
    resolveAppointmentCourse(
      {populationRole: "nonTeaching", course: "", sector: "Registrar"},
      "Registrar Records Unit",
    ),
    "Registrar Records Unit",
  );
  assert.equal(
    resolveAppointmentDepartment(
      {populationRole: "nonTeaching", department: "", sector: "Registrar"},
      "",
    ),
    "Registrar",
  );
  assert.throws(
    () => resolveAppointmentCourse({populationRole: "teaching", course: ""}, "x".repeat(161)),
    /too long/,
  );
});
