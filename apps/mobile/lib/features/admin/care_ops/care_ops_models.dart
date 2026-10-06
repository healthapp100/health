import '../../../models/appointment.dart';
import '../../../models/enums.dart';
import '../../../models/meal_plan.dart';

String? _nameOf(dynamic embedded) =>
    embedded is Map<String, dynamic> ? embedded['full_name'] as String? : null;
String? _phoneOf(dynamic embedded) =>
    embedded is Map<String, dynamic> ? embedded['phone'] as String? : null;

/// An appointment plus the names embedded by the single joined query. Names can be null when
/// row-level security hides the other party's profile; the UI falls back to a generic label.
class AppointmentRow {
  final Appointment appointment;
  final String? patientName;
  final String? patientPhone;
  final String? providerName;
  const AppointmentRow(this.appointment, {this.patientName, this.patientPhone, this.providerName});

  factory AppointmentRow.fromJson(Map<String, dynamic> json) => AppointmentRow(
        Appointment.fromJson(json),
        patientName: _nameOf(json['patient']),
        patientPhone: _phoneOf(json['patient']),
        providerName: _nameOf(json['provider']),
      );

  String get patientLabel => patientName ?? patientPhone ?? 'Patient';
  String get providerLabel => providerName ?? 'Provider';
}

class CheckInRow {
  final MonitoringCall call;
  final String? patientName;
  final String? patientPhone;
  final String? coachName;
  const CheckInRow(this.call, {this.patientName, this.patientPhone, this.coachName});

  factory CheckInRow.fromJson(Map<String, dynamic> json) => CheckInRow(
        MonitoringCall.fromJson(json),
        patientName: _nameOf(json['patient']),
        patientPhone: _phoneOf(json['patient']),
        coachName: _nameOf(json['coach']),
      );

  String get patientLabel => patientName ?? patientPhone ?? 'Patient';
  String get coachLabel => coachName ?? 'Coach';
}

class MealPlanRow {
  final MealPlan plan;
  final String? patientName;
  final String? patientPhone;
  const MealPlanRow(this.plan, {this.patientName, this.patientPhone});

  factory MealPlanRow.fromJson(Map<String, dynamic> json) => MealPlanRow(
        MealPlan.fromJson(json),
        patientName: _nameOf(json['patient']),
        patientPhone: _phoneOf(json['patient']),
      );

  String get patientLabel => patientName ?? patientPhone ?? 'Patient';
}

/// A verified provider from `provider_directory`.
class ProviderOption {
  final String id;
  final String name;
  final AppRole role;
  final String? specialty;
  const ProviderOption({required this.id, required this.name, required this.role, this.specialty});

  factory ProviderOption.fromJson(Map<String, dynamic> json) => ProviderOption(
        id: json['profile_id'] as String,
        name: json['full_name'] as String,
        role: AppRole.fromWire(json['role'] as String),
        specialty: json['specialty'] as String?,
      );

  String get label => specialty == null ? name : '$name · $specialty';
}
