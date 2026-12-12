import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "../../../core/theme/app_colors.dart";
import "../../saas/data/saas_repository.dart";
import "../../saas/models/saas_models.dart";

class OnboardingChecklistScreen extends ConsumerStatefulWidget {
  const OnboardingChecklistScreen({super.key});

  @override
  ConsumerState<OnboardingChecklistScreen> createState() => _OnboardingChecklistScreenState();
}

class _OnboardingChecklistScreenState extends ConsumerState<OnboardingChecklistScreen> {
  OnboardingChecklistModel? _checklist;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(saasRepositoryProvider).getOnboardingChecklist();
      if (mounted) setState(() { _checklist = data; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString().replaceAll("Exception: ", ""); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: AppColors.error)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, child: const Text("Retry")),
                    ],
                  ),
                )
              : _buildContent(context, _checklist!),
    );
  }

  Widget _buildContent(BuildContext context, OnboardingChecklistModel model) {
    return ListView(
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Welcome, ${model.companyName}", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    "Tenant Code: ${model.tenantCode ?? '-'} • Complete these steps to get billing fast.",
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ],
              ),
            ),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          ],
        ),
        const SizedBox(height: 18),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.outlineLight)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      "Setup Progress: ${model.completedSteps} of ${model.totalSteps} completed",
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const Spacer(),
                    Text(
                      "${model.completionPercentage}%",
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark, fontSize: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: model.totalSteps == 0 ? 0 : model.completedSteps / model.totalSteps,
                    minHeight: 10,
                    backgroundColor: AppColors.primaryContainer,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...model.steps.map((step) => Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.outlineLight)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: step.completed ? AppColors.successContainer : AppColors.primaryContainer,
                  child: Icon(
                    step.completed ? Icons.check_rounded : Icons.arrow_forward_rounded,
                    color: step.completed ? AppColors.success : AppColors.primaryDark,
                  ),
                ),
                title: Text(step.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(step.description, style: const TextStyle(fontSize: 12)),
                trailing: OutlinedButton(
                  onPressed: () => context.go(step.actionRoute),
                  child: Text(step.completed ? "Review" : "Setup"),
                ),
              ),
            )),
      ],
    );
  }
}
