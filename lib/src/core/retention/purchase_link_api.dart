import '../api_client.dart';
import '../session.dart';

enum FeedDeskPurchaseStore {
  appStore('app_store'),
  playStore('play_store'),
  adapty('adapty');

  const FeedDeskPurchaseStore(this.wireName);

  final String wireName;
}

class PurchaseLink {
  const PurchaseLink(this.store, this.subscriberKey);

  final FeedDeskPurchaseStore store;
  final String subscriberKey;

  Map<String, Object?> toJson() => {
    'provider': store.wireName,
    'subscriberKey': subscriberKey,
  };

  @override
  bool operator ==(Object other) =>
      other is PurchaseLink &&
      other.store == store &&
      other.subscriberKey == subscriberKey;

  @override
  int get hashCode => Object.hash(store, subscriberKey);
}

abstract interface class PurchaseLinkApi {
  Future<void> link(PurchaseLink link);
}

class RestPurchaseLinkApi implements PurchaseLinkApi {
  RestPurchaseLinkApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  @override
  Future<void> link(PurchaseLink link) async {
    await session.authorized(
      (token) => api.request(
        'POST',
        '/subscriber-links',
        token: token,
        body: link.toJson(),
      ),
    );
  }
}
