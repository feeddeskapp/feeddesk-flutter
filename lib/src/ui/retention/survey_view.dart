import 'package:flutter/material.dart';

import '../../core/navigation.dart';
import '../../core/retention/retention_api.dart';
import '../../core/retention/survey_flow.dart';
import '../../feeddesk_client.dart';
import '../../i18n/feeddesk_strings.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import 'offer_card.dart';

class SurveyView extends StatefulWidget {
  const SurveyView({super.key, required this.surveyId});

  final String surveyId;

  @override
  State<SurveyView> createState() => _SurveyViewState();
}

class _SurveyViewState extends State<SurveyView> {
  SurveyFlow? _flow;
  FeedDeskClient? _client;
  final _text = TextEditingController();
  final _detail = TextEditingController();

  SurveyFlow get flow => _flow!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_flow != null) return;
    final client = FeedDeskSheetContext.of(context).client;
    _client = client;
    _flow = SurveyFlow(
      surveyId: widget.surveyId,
      api: client.retention,
      offers: client.offers,
      submitFeedback: (draft) => client.feedback.submit(draft),
    )..start();
  }

  @override
  void dispose() {
    _flow?.dispose();
    _text.dispose();
    _detail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final (title, subtitle) = switch (flow.step) {
          SurveyStep.bugReport => (s.t('survey.technical.title'), null),
          SurveyStep.featureRequest => (s.t('survey.missing.title'), null),
          SurveyStep.thanks => (s.t('survey.thanks.title'), null),
          _ => (s.t('survey.title'), s.t('survey.subtitle')),
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FeedDeskHeader(title: title, subtitle: subtitle),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey(flow.step),
                  child: _body(context, s, sheet.onClose),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context, FeedDeskStrings s, VoidCallback onClose) {
    switch (flow.step) {
      case SurveyStep.loading:
        return const FeedDeskLoading();
      case SurveyStep.reasons:
      case SurveyStep.submitting:
        final submitting = flow.step == SurveyStep.submitting;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            RadioGroup<SurveyReason>(
              groupValue: flow.selected,
              onChanged: (value) {
                if (value != null && !submitting) flow.select(value);
              },
              child: Column(
                children: [
                  for (final reason in flow.reasons)
                    RadioListTile<SurveyReason>(
                      key: ValueKey('feeddesk.survey.${reason.wireName}'),
                      value: reason,
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.t('survey.reason.${reason.wireName}')),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('feeddesk.survey.text'),
              controller: _text,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              enabled: !submitting,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: s.t('survey.other.placeholder'),
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('feeddesk.survey.send'),
              onPressed: flow.selected == null || submitting
                  ? null
                  : () => flow.submit(text: _text.text),
              child: Text(s.t(submitting ? 'action.sending' : 'action.send')),
            ),
          ],
        );
      case SurveyStep.offer:
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            FeedDeskOfferCard(
              offer: flow.offer!,
              presenter: flow.offers,
              strings: s,
              busy: flow.busy,
              unavailable: flow.offerUnavailable,
              onAccept: flow.acceptOffer,
              onDismiss: flow.declineOffer,
            ),
          ],
        );
      case SurveyStep.bugReport:
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            if ((_client?.remoteConfig?.chatEnabled ?? false)) ...[
              OutlinedButton.icon(
                key: const ValueKey('feeddesk.survey.chat'),
                icon: const Icon(Icons.forum_outlined),
                label: Text(s.t('survey.technical.chat')),
                onPressed: () {
                  flow.finish();
                  _client?.open(
                    const FeedDeskRoute(tab: FeedDeskTab.chat, compose: true),
                  );
                },
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              key: const ValueKey('feeddesk.survey.detail'),
              controller: _detail,
              minLines: 4,
              maxLines: 8,
              maxLength: 5000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: s.t('form.message.label'),
                hintText: s.t('form.message.placeholder.bug'),
                alignLabelWithHint: true,
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('feeddesk.survey.report'),
              onPressed: flow.busy ? null : () => flow.submitBug(_detail.text),
              child: Text(s.t('survey.technical.report')),
            ),
          ],
        );
      case SurveyStep.featureRequest:
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          children: [
            TextField(
              key: const ValueKey('feeddesk.survey.detail'),
              controller: _detail,
              minLines: 4,
              maxLines: 8,
              maxLength: 5000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: s.t('survey.missing.placeholder'),
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('feeddesk.survey.feature'),
              onPressed: flow.busy
                  ? null
                  : () => flow.submitFeature(_detail.text),
              child: Text(s.t('action.send')),
            ),
          ],
        );
      case SurveyStep.thanks:
        return FeedDeskMessageState(
          icon: Icons.check_circle_outline,
          title: s.t('survey.thanks.title'),
          message: s.t('survey.thanks.message'),
          actionLabel: s.t('action.close'),
          onAction: onClose,
        );
      case SurveyStep.error:
        return FeedDeskErrorState(error: flow.error, onRetry: flow.retry);
    }
  }
}
