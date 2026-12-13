/// Labelled placeholder content for the Trendyol-style product page.
///
/// Nothing here comes from the server. Every block is tagged with
/// `BACKEND: AVAILABLE <endpoint>` when the current API already returns the
/// data (not wired yet), or `BACKEND: MISSING <what is needed>` when the API
/// has no source for it. See BACKEND_HOOKS.md at the repo root.
library;

class PdpCampaign {
  const PdpCampaign({required this.title, required this.detail, this.code});

  final String title;
  final String detail;
  final String? code;
}

class PdpQuestion {
  const PdpQuestion({
    required this.author,
    required this.date,
    required this.question,
    this.answer,
  });

  final String author;
  final String date;
  final String question;
  final String? answer;
}

class PdpOtherSeller {
  const PdpOtherSeller({
    required this.name,
    required this.score,
    required this.delivery,
    required this.priceSyp,
  });

  final String name;
  final String score;
  final String delivery;
  final int priceSyp;
}

abstract final class PdpMock {
  // BACKEND: MISSING other sellers offering the same product (no offers/other-sellers endpoint)
  static const otherSellers = <PdpOtherSeller>[
    PdpOtherSeller(
      name: 'بقالية الحي',
      score: '9.6',
      delivery: 'التسليم: خلال يومين',
      priceSyp: 45000,
    ),
  ];
}
