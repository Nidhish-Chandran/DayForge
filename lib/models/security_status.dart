/// Explicit status for each privacy and security capability.
///
/// Used so the UI never claims encryption or locking is active before it is
/// actually implemented and verified.
enum SecurityCapabilityState {
  active(label: 'Active'),
  ready(label: 'Ready'),
  unavailable(label: 'Unavailable'),
  planned(label: 'Planned');

  const SecurityCapabilityState({required this.label});

  final String label;
}

class SecurityCapabilityStatus {
  const SecurityCapabilityStatus({
    required this.title,
    required this.description,
    required this.state,
  });

  final String title;
  final String description;
  final SecurityCapabilityState state;
}
