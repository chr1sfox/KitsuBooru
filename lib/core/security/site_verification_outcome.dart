import '../booru/booru_models.dart';

/// Public metadata from the verified post. Never contains browser credentials.
class SiteVerificationResult {
  const SiteVerificationResult(
      {this.pageTagCategories = const {}, this.pageRating});
  final Map<String, TagCategory> pageTagCategories;
  final PostRating? pageRating;
}

class SiteVerificationOutcome extends SiteVerificationResult {
  const SiteVerificationOutcome(
      {required this.verified, super.pageTagCategories, super.pageRating});
  final bool verified;
}
