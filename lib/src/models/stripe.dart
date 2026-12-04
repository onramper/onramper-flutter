/// Link sign-in order in the Stripe checkout, for demo and QA builds
/// ([OnramperClient.setStripeLinkSignInOverride]). Production apps follow
/// Onramper's setting for the partner.
enum StripeLinkSignIn {
  /// Returning Link users sign in to Link before Apple Pay.
  beforePayment('before_payment'),

  /// Apple Pay first, then Link.
  afterPayment('after_payment');

  const StripeLinkSignIn(this.wireName);

  /// Value sent to the native SDK.
  final String wireName;
}
