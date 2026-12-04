import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/campus_location.dart';
import '../models/campus_quest.dart';
import '../models/feedback_submission.dart';
import '../services/auth_service.dart';
import '../services/feedback_service.dart';
import '../services/locations_service.dart';
import '../services/quests_service.dart';
import '../theme/app_colors.dart';
import '../widgets/app_layout.dart';
import 'my_feedback_screen.dart';

const int _titleMax = 80;
const int _messageMax = 1000;

/// The feedback form, reached from Settings (or "Report a problem" on a
/// quest). Players pick a category, give a short title and the details,
/// can link a quest or location, and rate the app. The admin reviews it in
/// Insights & Reports; its status and any reply show under My Feedback.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({
    super.key,
    this.initialType = 'general',
    this.questId,
    this.questName,
    this.locationId,
    this.locationName,
  });

  final String initialType;
  final String? questId;
  final String? questName;
  final String? locationId;
  final String? locationName;

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

enum _Related { none, quest, location }

class _FeedbackScreenState extends State<FeedbackScreen> {
  final FeedbackService _feedbackService = FeedbackService();
  final QuestsService _questsService = QuestsService();
  final LocationsService _locationsService = LocationsService();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _messageController = TextEditingController();

  late String _type = widget.initialType;
  int _rating = 0;
  bool _isSubmitting = false;
  bool _submitted = false;

  late _Related _related = widget.questId != null
      ? _Related.quest
      : widget.locationId != null
          ? _Related.location
          : _Related.none;
  late String? _questId = widget.questId;
  late String? _locationId = widget.locationId;
  List<CampusQuest>? _quests;
  List<CampusLocation>? _locations;

  @override
  void initState() {
    super.initState();
    _loadChoices();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadChoices() async {
    var quests = <CampusQuest>[];
    var locations = <CampusLocation>[];
    try {
      quests = [...await _questsService.fetchAllQuests()]..sort((a, b) => a.name.compareTo(b.name));
      locations = [...await _locationsService.fetchAllLocations()]..sort((a, b) => a.name.compareTo(b.name));
    } catch (_) {
      // The form still works without the lists.
    }
    if (!mounted) return;
    setState(() {
      _quests = quests;
      _locations = locations;
    });
  }

  String get _platform => kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

  String? _questName(String? id) {
    if (id == null) return null;
    if (id == widget.questId && widget.questName != null) return widget.questName;
    for (final q in _quests ?? const <CampusQuest>[]) {
      if (q.id == id) return q.name;
    }
    return null;
  }

  String? _locationName(String? id) {
    if (id == null) return null;
    if (id == widget.locationId && widget.locationName != null) return widget.locationName;
    for (final l in _locations ?? const <CampusLocation>[]) {
      if (l.id == id) return l.name;
    }
    return null;
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final message = _messageController.text.trim();
    if (title.isEmpty) {
      _snack('Please add a short title.');
      return;
    }
    if (message.isEmpty) {
      _snack('Please describe your feedback before submitting.');
      return;
    }

    final auth = context.read<AuthService>();
    final userId = auth.currentUser?.uid;
    final profile = auth.userProfile;
    if (userId == null || profile == null) return;

    // A quest picked from its own screen also carries its location.
    final questId = _related == _Related.quest ? _questId : null;
    final locationId = switch (_related) {
      _Related.location => _locationId,
      _Related.quest => questId == widget.questId ? widget.locationId : null,
      _Related.none => null,
    };

    setState(() => _isSubmitting = true);
    try {
      await _feedbackService.submitFeedback(FeedbackSubmission(
        userId: userId,
        userName: profile.displayName,
        userType: profile.userType.value,
        type: _type,
        title: title,
        rating: _rating > 0 ? _rating : null,
        message: message,
        relatedQuestId: questId,
        relatedQuestName: _questName(questId),
        relatedLocationId: locationId,
        relatedLocationName: _locationName(locationId),
        platform: _platform,
      ));
      if (mounted) setState(() => _submitted = true);
    } catch (error) {
      if (mounted) _snack('Could not submit feedback: $error');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _openMyFeedback() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyFeedbackScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.headerGradientStart, AppColors.headerGradientEnd]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 12, 20),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      ),
                    ),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: 4, right: 8),
                        // One line; shrinks a little beside the My Feedback
                        // button on 320 px phones with large text.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Feedback', maxLines: 1, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _openMyFeedback,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: const Icon(Icons.history, size: 18),
                      label: const Text('My Feedback', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _submitted ? _buildSuccessView(colors) : _buildFormView(colors),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(AppColors colors) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: colors.successBackground, borderRadius: BorderRadius.circular(999)),
              child: Icon(Icons.check_circle, color: colors.successText, size: 40),
            ),
            const SizedBox(height: 20),
            Text('Feedback Submitted', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: colors.textPrimary)),
            const SizedBox(height: 8),
            Text(
              'Thank you for helping us improve UMSQuest! You can follow its status and our reply under My Feedback.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textSecondary, fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandGreen,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MyFeedbackScreen())),
              child: Text('View My Feedback', style: TextStyle(color: AppColors.brandGreen, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(AppColors colors, String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: colors.textMuted),
      filled: true,
      fillColor: colors.inputFill,
      counterStyle: TextStyle(color: colors.textMuted, fontSize: 11),
      contentPadding: const EdgeInsets.all(14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    );
  }

  Widget _label(AppColors colors, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: colors.textPrimary)),
    );
  }

  Widget _buildFormView(AppColors colors) {
    final type = feedbackTypeFor(_type);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppLayout.pagePadding(context, regular: 20),
        20,
        AppLayout.pagePadding(context, regular: 20),
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _label(colors, 'What is it about?'),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final t in feedbackTypes)
                  SizedBox(
                    width: width,
                    child: _TypeOption(
                      colors: colors,
                      icon: t.icon,
                      label: t.label,
                      selected: _type == t.key,
                      onTap: () => setState(() {
                        _type = t.key;
                        if (_related == _Related.none && t.key == 'quest') _related = _Related.quest;
                        if (_related == _Related.none && t.key == 'location') _related = _Related.location;
                      }),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _label(colors, 'Title'),
        TextField(
          controller: _titleController,
          maxLength: _titleMax,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: colors.textPrimary),
          decoration: _inputDecoration(colors, 'A short summary, e.g. "GPS check-in did not work"'),
        ),
        const SizedBox(height: 8),
        _label(colors, 'Details'),
        TextField(
          controller: _messageController,
          maxLines: 6,
          maxLength: _messageMax,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: colors.textPrimary),
          decoration: _inputDecoration(colors, type.hint),
        ),
        const SizedBox(height: 12),
        _label(colors, 'Related to (optional)'),
        _buildRelatedPicker(colors),
        const SizedBox(height: 20),
        _label(colors, 'Rate UMSQuest (optional)'),
        Row(
          children: List.generate(5, (index) {
            final starValue = index + 1;
            final filled = starValue <= _rating;
            return InkWell(
              onTap: () => setState(() => _rating = _rating == starValue ? 0 : starValue),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  filled ? Icons.star : Icons.star_border,
                  color: filled ? AppColors.brandGold : colors.iconMuted,
                  size: 32,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandGreen,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: _isSubmitting
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Submit Feedback', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }

  Widget _buildRelatedPicker(AppColors colors) {
    Widget choice(String label, _Related value) {
      final selected = _related == value;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _related = value),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? colors.successBackground : colors.cardBackground,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? AppColors.brandGreen : colors.cardBorder),
            ),
            // One line; shrinks a little rather than wrapping on 320 px phones.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: selected ? AppColors.brandGreen : colors.textSecondary),
              ),
            ),
          ),
        ),
      );
    }

    Widget dropdown({
      required String hint,
      required String? value,
      required List<DropdownMenuItem<String>> items,
      required ValueChanged<String?> onChanged,
    }) {
      final known = items.any((i) => i.value == value);
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: colors.inputFill, borderRadius: BorderRadius.circular(14)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: known ? value : null,
            hint: Text(hint, style: TextStyle(color: colors.textMuted)),
            dropdownColor: colors.cardBackground,
            style: TextStyle(color: colors.textPrimary, fontSize: 14),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );
    }

    final quests = _quests;
    final locations = _locations;
    const loading = Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            choice('Nothing', _Related.none),
            const SizedBox(width: 8),
            choice('A quest', _Related.quest),
            const SizedBox(width: 8),
            choice('A location', _Related.location),
          ],
        ),
        if (_related == _Related.quest)
          quests == null
              ? loading
              : dropdown(
                  hint: 'Choose the quest',
                  value: _questId,
                  items: [
                    if (widget.questId != null && !quests.any((q) => q.id == widget.questId))
                      DropdownMenuItem(value: widget.questId, child: Text(widget.questName ?? 'This quest', overflow: TextOverflow.ellipsis)),
                    for (final q in quests) DropdownMenuItem(value: q.id, child: Text(q.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (id) => setState(() => _questId = id),
                ),
        if (_related == _Related.location)
          locations == null
              ? loading
              : dropdown(
                  hint: 'Choose the location',
                  value: _locationId,
                  items: [
                    if (widget.locationId != null && !locations.any((l) => l.id == widget.locationId))
                      DropdownMenuItem(value: widget.locationId, child: Text(widget.locationName ?? 'This location', overflow: TextOverflow.ellipsis)),
                    for (final l in locations) DropdownMenuItem(value: l.id, child: Text(l.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (id) => setState(() => _locationId = id),
                ),
      ],
    );
  }
}

class _TypeOption extends StatelessWidget {
  const _TypeOption({
    required this.colors,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppColors colors;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? colors.successBackground : colors.cardBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.brandGreen : colors.cardBorder, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? AppColors.brandGreen : colors.textSecondary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.brandGreen : colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
