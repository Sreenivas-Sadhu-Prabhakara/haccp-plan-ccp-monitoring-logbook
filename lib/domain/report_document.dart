/// The printed report: the plan page and the log cards, in ONE file.
///
/// **This layout is this tool's own.** It is not a prescribed FSSAI or FDA
/// Philippines form, no heading or field order here is taken from a published
/// form, and this app states no form number. That sentence is printed on the
/// first page of every report and repeated in the README, the Pages explainer
/// and on screen - see `ownLayout` in `disclosures.dart`, which is the string
/// this file prints.
///
/// It lives in one file on purpose. A layout spread across several files drifts
/// apart, and a report that prints one thing while the screen shows another is
/// worse than no report. Everything a reader sees on paper - the plan page, the
/// log cards, the alerts, the chain block, the full entry list - is generated
/// here, from the same [MonitoringRollUp] the home screen draws from.
///
/// The output is a single self-contained HTML document: no stylesheet, script,
/// font or image from anywhere, so it opens in any browser with no network and
/// prints to PDF from the browser's own print dialog. This app produces no PDF
/// binary of its own and does not claim to.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'disclosures.dart';
import 'limits.dart';
import 'log_entry.dart';
import 'logbook.dart';
import 'monitoring.dart';
import 'plan.dart';

/// Escapes text for HTML. Everything the operator typed goes through this.
String esc(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String _p(String text) => '<p>${esc(text)}</p>';

String _field(String label, String value) =>
    '<div class="f"><span class="k">${esc(label)}</span>'
    '<span class="v">${value.trim().isEmpty ? '<em class="gap">not recorded</em>' : esc(value)}</span></div>';

String _statusClass(ReadingStatus status) => switch (status) {
  ReadingStatus.inLimit => 'ok',
  ReadingStatus.outOfLimit => 'bad',
  ReadingStatus.notRecorded => 'bad',
  ReadingStatus.noLimitSet => 'bad',
  ReadingStatus.unitMismatch => 'bad',
};

/// Builds the whole report.
///
/// [printedAt] is the device clock at the moment of printing, and it is
/// printed: a report is a snapshot, and a reader has to know of what moment.
String buildReportHtml({
  required Logbook book,
  required MonitoringRollUp rollUp,
  required ChainVerification chain,
  required DateTime printedAt,
}) {
  final plan = book.plan;
  final b = StringBuffer();

  b.writeln('<!doctype html>');
  b.writeln('<html lang="en"><head><meta charset="utf-8">');
  b.writeln('<meta name="viewport" content="width=device-width, '
      'initial-scale=1">');
  b.writeln(
    '<title>HACCP plan and CCP monitoring log - '
    '${esc(plan.organisationName.trim().isEmpty ? 'unnamed business' : plan.organisationName)} - '
    '${esc(rollUp.from.iso)} to ${esc(rollUp.to.iso)}</title>',
  );
  b.writeln(_style());
  b.writeln('</head><body>');

  // ------------------------------------------------------------ cover
  b.writeln('<header>');
  b.writeln('<h1>HACCP plan and CCP monitoring log</h1>');
  b.writeln(
    '<p class="sub">${esc(plan.organisationName.trim().isEmpty ? 'BUSINESS NOT NAMED' : plan.organisationName)}'
    ' &nbsp;|&nbsp; ${esc(rollUp.from.label)} to ${esc(rollUp.to.label)}</p>',
  );
  b.writeln('</header>');

  b.writeln('<div class="stamp ${plan.isDraft ? 'bad' : 'ok'}">');
  b.writeln('<strong>${esc(plan.stamp)}</strong>');
  b.writeln('</div>');

  b.writeln('<div class="warn">');
  b.writeln('<strong>Read this first</strong>');
  for (final text in reportDisclosures) {
    b.writeln(_p(text));
  }
  b.writeln('</div>');

  b.writeln('<section><h2>This report</h2><div class="fields">');
  b.writeln(_field('Business', plan.organisationName));
  b.writeln(_field('Site', plan.siteAddress));
  b.writeln(_field('Licence reference (as typed, not verified)',
      plan.licenceReference));
  b.writeln(_field('Inspected against (operator\'s own note)',
      plan.frameworkNote));
  b.writeln(_field('Scope of this plan', plan.scopeNote));
  b.writeln(_field('Plan prepared by', plan.preparedBy));
  b.writeln(_field('Plan prepared on', plan.preparedOn?.label ?? ''));
  b.writeln(_field('Plan version', 'v${plan.version}'));
  b.writeln(_field('Period covered',
      '${rollUp.from.label} to ${rollUp.to.label}'));
  b.writeln(_field('Printed at (this device\'s clock)', stampLabel(printedAt)));
  b.writeln(_field('Log entries at printing', '${chain.entryCount}'));
  b.writeln(_field('Head hash at printing', chain.headHash));
  b.writeln(_field(
    'LOGGED LATE threshold (this tool\'s own setting)',
    '${plan.lateAfterMinutes} minutes after the asserted monitoring time',
  ));
  b.writeln('</div>');
  b.writeln(_p(
    'Hold the entry count and the head hash above. They are how you tell '
    'later that the log you are shown is the same log, with nothing removed '
    'from the end of it.',
  ));
  b.writeln('</section>');

  // ------------------------------------------------- the roll-up and alerts
  b.writeln('<section><h2>This period at a glance</h2>');
  b.writeln(
    '<div class="stamp ${rollUp.problems > 0 || rollUp.slotsExpected == 0 ? 'bad' : 'ok'}">'
    '<strong>${esc(rollUp.stamp)}</strong><br>${esc(rollUp.countsLine)}</div>',
  );
  if (rollUp.slotsExpected == 0) {
    b.writeln(_p(
      'The plan expected no readings in this period. That is not a clean '
      'period: it means no CCP in the plan had monitoring slots covering '
      'these days. Check the plan.',
    ));
  }
  if (rollUp.correctionCount > 0) {
    b.writeln(_p(
      '${rollUp.correctionCount} entr'
      '${rollUp.correctionCount == 1 ? 'y supersedes an' : 'ies supersede'} '
      'earlier entr${rollUp.correctionCount == 1 ? 'y' : 'ies'}. Both the '
      'correction and what it replaced are in the full log below.',
    ));
  }
  b.writeln('</section>');

  b.writeln('<section><h2>Alerts</h2>');
  if (rollUp.alerts.isEmpty) {
    b.writeln(_p(
      'Nothing to flag about how this period was recorded. That is a '
      'statement about the records, not about the food.',
    ));
  } else {
    b.writeln('<ol class="alerts">');
    for (final alert in rollUp.alerts) {
      b.writeln('<li class="${alert.level == FindingLevel.severe ? 'bad' : 'warn-row'}">');
      for (final line in alert.lines) {
        b.writeln(_p(line));
      }
      b.writeln('</li>');
    }
    b.writeln('</ol>');
  }
  b.writeln('</section>');

  // --------------------------------------------------------- the plan page
  b.writeln('<section class="page-break"><h2>The plan, as recorded</h2>');
  b.writeln(_p(ownLayout));
  if (plan.isDraft) {
    b.writeln('<div class="warn"><strong>This plan is a DRAFT. '
        '${plan.gaps.length} thing(s) are not filled in:</strong><ul>');
    for (final gap in plan.gaps) {
      b.writeln('<li>${esc(gap)}</li>');
    }
    b.writeln('</ul></div>');
  }

  if (plan.steps.isEmpty) {
    b.writeln(_p('No process steps have been recorded.'));
  }
  for (final step in plan.steps) {
    b.writeln('<div class="step">');
    b.writeln('<h3>${esc(step.name)}</h3>');
    if (step.description.trim().isNotEmpty) {
      b.writeln(_p(step.description));
    }
    final hazards = plan.hazardsForStep(step.id);
    if (hazards.isEmpty) {
      b.writeln(_p('No hazards recorded at this step.'));
    } else {
      b.writeln('<table><thead><tr><th>Hazard</th><th>Type</th>'
          '<th>Control measure</th><th>Why significant here</th>'
          '<th>Identified by</th></tr></thead><tbody>');
      for (final hazard in hazards) {
        b.writeln(
          '<tr><td>${esc(hazard.description)}</td>'
          '<td>${esc(hazard.category.label)}</td>'
          '<td>${esc(hazard.controlMeasure)}</td>'
          '<td>${esc(hazard.reasoning)}</td>'
          '<td>${esc(hazard.identifiedBy)}'
          '${hazard.identifiedOn == null ? '' : ', ${esc(hazard.identifiedOn!.label)}'}'
          '</td></tr>',
        );
      }
      b.writeln('</tbody></table>');
    }

    for (final ccp in plan.ccpsForStep(step.id)) {
      b.writeln(_ccpBlock(ccp));
    }
    b.writeln('</div>');
  }
  b.writeln('</section>');

  // ---------------------------------------------------------- the log cards
  b.writeln('<section class="page-break"><h2>Daily log cards</h2>');
  b.writeln(_p(missingReadingIsAFailure));
  if (rollUp.cards.isEmpty) {
    b.writeln(_p(
      'No log cards for this period: the plan expected no monitoring on these '
      'days.',
    ));
  }
  for (final card in rollUp.cards) {
    b.writeln('<div class="card">');
    b.writeln('<h3>${esc(card.day.label)} - ${esc(card.ccpLabel)}</h3>');
    b.writeln('<table><thead><tr><th>Slot</th><th>Reading</th>'
        '<th>Status</th><th>Monitored at (asserted)</th>'
        '<th>Recorded at (device clock)</th><th>By</th>'
        '<th>Corrective action</th></tr></thead><tbody>');
    for (final slot in card.slots) {
      b.writeln(_slotRow(slot));
    }
    b.writeln('</tbody></table>');
    b.writeln('</div>');
  }
  b.writeln('</section>');

  // ------------------------------------------------------------- the chain
  b.writeln('<section class="page-break"><h2>The log, entry by entry</h2>');
  b.writeln('<div class="stamp ${chain.needsAttention ? 'bad' : 'ok'}">'
      '<strong>${esc(chain.headline)}</strong></div>');
  b.writeln(_p(chainCaveat));
  if (book.entries.isEmpty) {
    b.writeln(_p('The log is empty.'));
  } else {
    b.writeln('<table class="log"><thead><tr><th>#</th><th>Kind</th>'
        '<th>CCP / slot</th><th>Reading</th><th>Monitored</th>'
        '<th>Recorded</th><th>By</th><th>Note</th>'
        '<th>prev hash</th><th>hash</th><th>form</th></tr></thead><tbody>');
    for (var i = 0; i < book.entries.length; i++) {
      final entry = book.entries[i];
      final superseded = book.isSuperseded(entry.id);
      b.writeln(
        '<tr class="${superseded ? 'superseded' : ''}">'
        '<td>${i + 1}</td>'
        '<td>${esc(entry.kind.label)}'
        '${entry.isCorrection ? '<br><strong>CORRECTION</strong>' : ''}'
        '${superseded ? '<br><strong>SUPERSEDED</strong>' : ''}</td>'
        '<td>${esc(entry.ccp.ccpLabel)}<br>${esc(entry.ccp.slotLabel)}</td>'
        '<td>${esc(entry.readingLabel)}</td>'
        '<td>${esc(stampLabel(entry.monitoredAt))}</td>'
        '<td>${esc(stampLabel(entry.recordedAt))}'
        '${entry.isLoggedLate(plan.lateAfter) ? '<br><strong>LOGGED LATE by ${esc(gapLabel(entry.recordingDelay))}</strong>' : ''}</td>'
        '<td>${esc(entry.observedBy)}</td>'
        '<td>${esc(_entryNote(entry))}</td>'
        '<td class="hash">${esc(shortHash(entry.prevHash))}</td>'
        '<td class="hash">${esc(shortHash(entry.entryHash))}</td>'
        '<td class="hash">${esc(entry.canonicalVersion)}</td>'
        '</tr>',
      );
    }
    b.writeln('</tbody></table>');
    b.writeln(_p(
      'Hashes are shortened to 12 characters for reading. The full sha256 of '
      'the head entry is on the first page.',
    ));
  }
  b.writeln('</section>');

  b.writeln('<footer>');
  b.writeln(_p(dataLocation));
  b.writeln(_p(noSeededLimits));
  b.writeln(_p(
    'HACCP Plan and CCP Monitoring Logbook - part of Open MSME. Free and '
    'open source, MIT licence. No network calls, no account, no telemetry.',
  ));
  b.writeln('</footer>');

  b.writeln('</body></html>');
  return b.toString();
}

String _entryNote(LogEntry entry) {
  final parts = <String>[];
  if (entry.noReadingReason.trim().isNotEmpty) {
    parts.add('No reading taken: ${entry.noReadingReason.trim()}');
  }
  if (entry.note.trim().isNotEmpty) parts.add(entry.note.trim());
  if (entry.actionTaken.trim().isNotEmpty) {
    parts.add('Action: ${entry.actionTaken.trim()}');
  }
  if (entry.productDisposition.trim().isNotEmpty) {
    parts.add('Product: ${entry.productDisposition.trim()}');
  }
  if (entry.kind == LogEntryKind.correctiveAction) {
    parts.add(
      entry.backInControl
          ? 'Reported back under control'
          : 'REPORTED STILL OUT OF CONTROL',
    );
  }
  if (entry.supersedeReason.trim().isNotEmpty) {
    parts.add('Supersedes an earlier entry: ${entry.supersedeReason.trim()}');
  }
  return parts.join(' | ');
}

String _slotRow(SlotState slot) {
  final entry = slot.entry;
  final action = slot.actions.isEmpty
      ? (slot.isProblem ? 'NONE RECORDED' : '-')
      : slot.actions
            .map(
              (a) =>
                  '${a.actionTaken.trim()}'
                  '${a.productDisposition.trim().isEmpty ? '' : ' (product: ${a.productDisposition.trim()})'}'
                  '${a.backInControl ? '' : ' [STILL OUT OF CONTROL]'}',
            )
            .join('; ');
  return '<tr class="${_statusClass(slot.status)}">'
      '<td>${esc(slot.slotLabel)}</td>'
      '<td>${esc(entry?.readingLabel ?? 'NO READING')}</td>'
      '<td><strong>${esc(slot.status.stamp)}</strong>'
      '${slot.verdict.onBoundary ? '<br>exactly on the boundary' : ''}'
      '${slot.isOpen ? '<br>OPEN' : ''}</td>'
      '<td>${entry == null ? '<em class="gap">nothing recorded</em>' : esc(stampLabel(entry.monitoredAt))}</td>'
      '<td>${entry == null ? '<em class="gap">nothing recorded</em>' : esc(stampLabel(entry.recordedAt))}'
      '${slot.loggedLate ? '<br><strong>LOGGED LATE by ${esc(gapLabel(slot.recordingDelay))}</strong>' : ''}</td>'
      '<td>${esc(entry?.observedBy ?? '')}</td>'
      '<td>${esc(action)}</td>'
      '</tr>';
}

String _ccpBlock(Ccp ccp) {
  final b = StringBuffer();
  b.writeln('<div class="ccp">');
  b.writeln('<h4>CCP: ${esc(ccp.label)}'
      '${ccp.isRetired ? ' (RETIRED ${esc(ccp.retiredOn!.label)})' : ''}</h4>');
  b.writeln('<div class="fields">');
  b.writeln(_field('Determined a CCP because (operator\'s determination)',
      ccp.determination));
  b.writeln(_field('Determined by', ccp.determinedBy));
  b.writeln(_field('Determined on', ccp.determinedOn?.label ?? ''));
  final limit = ccp.limit;
  b.writeln(_field('Critical limit', limitLineFor(limit)));
  b.writeln(_field('Source and validation of that limit', sourceLineFor(limit)));
  b.writeln(_field('What is monitored', ccp.monitoringWhat));
  b.writeln(_field('How', ccp.monitoringHow));
  b.writeln(_field('How often', ccp.monitoringFrequency));
  b.writeln(_field('By whom', ccp.monitoringWho));
  b.writeln(_field(
    'Monitoring slots per day',
    ccp.slots.isEmpty
        ? ''
        : ccp.slots.map((s) => s.label).join(', '),
  ));
  b.writeln(_field('Corrective action on a deviation', ccp.correctiveAction));
  b.writeln(_field('Verification', ccp.verification));
  b.writeln(_field('Monitoring expected from', ccp.addedOn.label));
  b.writeln('</div>');
  if (limit != null && !limit.confirmed) {
    b.writeln('<p class="bad-text"><strong>This critical limit has NOT been '
        'confirmed in this app.</strong> Everything recorded against it is a '
        'draft.</p>');
  }
  if (limit == null) {
    b.writeln('<p class="bad-text"><strong>NO CRITICAL LIMIT IS SET for this '
        'CCP.</strong> Readings here are recorded as "no limit set" and are '
        'never shown as in limit.</p>');
  }
  if (ccp.gaps.isNotEmpty) {
    b.writeln('<p class="bad-text">Not filled in: '
        '${esc(ccp.gaps.join('; '))}.</p>');
  }
  b.writeln('</div>');
  return b.toString();
}

/// One stylesheet, inline, so the document needs nothing from anywhere.
String _style() => '''
<style>
  :root { color-scheme: light; }
  * { box-sizing: border-box; }
  body { font-family: Georgia, "Times New Roman", serif; color: #1a1a1a;
         background: #fff; margin: 0 auto; padding: 24px; max-width: 1000px;
         line-height: 1.45; }
  header { border-bottom: 3px solid #1a1a1a; padding-bottom: 10px;
           margin-bottom: 16px; }
  h1 { font-size: 24px; margin: 0 0 4px; }
  h2 { font-size: 19px; margin: 26px 0 8px; border-bottom: 1px solid #999;
       padding-bottom: 4px; }
  h3 { font-size: 16px; margin: 18px 0 6px; }
  h4 { font-size: 15px; margin: 14px 0 6px; }
  p { margin: 6px 0; }
  .sub { font-size: 15px; color: #444; margin: 0; }
  .stamp { border: 2px solid #1a1a1a; padding: 10px 12px; margin: 12px 0;
           font-size: 15px; }
  .stamp.bad, .bad-text { border-color: #8a1c1c; color: #8a1c1c; }
  .stamp.ok { border-color: #1c6b2f; color: #1c6b2f; }
  .warn { border: 2px solid #8a5a1c; padding: 10px 12px; margin: 12px 0;
          font-size: 13px; color: #5a3a10; }
  .fields { display: block; margin: 8px 0; }
  .f { display: flex; gap: 10px; border-bottom: 1px dotted #bbb;
       padding: 4px 0; font-size: 14px; }
  .k { flex: 0 0 38%; color: #555; }
  .v { flex: 1 1 auto; }
  .gap { color: #8a1c1c; font-style: italic; }
  table { border-collapse: collapse; width: 100%; margin: 8px 0;
          font-size: 13px; }
  th, td { border: 1px solid #999; padding: 5px 7px; text-align: left;
           vertical-align: top; }
  th { background: #eee; }
  tr.bad td { background: #fbeaea; }
  tr.ok td { background: #f0f7f1; }
  tr.superseded td { color: #666; text-decoration: line-through; }
  tr.superseded td strong { text-decoration: none; }
  .hash { font-family: "Courier New", monospace; font-size: 11px; }
  .step { margin: 18px 0; padding-left: 10px;
          border-left: 3px solid #bbb; }
  .ccp { margin: 12px 0; padding: 8px 10px; border: 1px solid #666; }
  .card { margin: 14px 0; }
  .alerts li { margin-bottom: 10px; padding: 6px 8px; }
  .alerts li.bad { border-left: 4px solid #8a1c1c; }
  .alerts li.warn-row { border-left: 4px solid #8a5a1c; }
  footer { margin-top: 28px; border-top: 1px solid #999; padding-top: 10px;
           font-size: 12px; color: #444; }
  @media print {
    body { padding: 0; max-width: none; font-size: 11pt; }
    .page-break { page-break-before: always; }
    tr, .ccp, .card, .alerts li { page-break-inside: avoid; }
  }
</style>''';

/// The file name a report is handed over under. No business name, no licence
/// number and no person: a file name travels through mail subjects, chat
/// previews and cloud listings, and none of those need to say whose food
/// safety records these are.
String reportFileName(LogDate from, LogDate to) =>
    'haccp-ccp-log-${from.iso}-to-${to.iso}.html';

/// A one-line summary for a share subject. Same rule: no identifiers.
String reportSubject(MonitoringRollUp rollUp) =>
    'CCP monitoring log ${rollUp.from.iso} to ${rollUp.to.iso} - '
    '${rollUp.stamp}';
