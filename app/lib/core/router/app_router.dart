import 'package:go_router/go_router.dart';
import 'package:smartledger/core/widgets/app_shell.dart';
import 'package:smartledger/features/budget/presentation/budget_screen.dart';
import 'package:smartledger/features/capture/presentation/capture_screen.dart';
import 'package:smartledger/features/category/presentation/category_list_screen.dart';
import 'package:smartledger/features/draft/presentation/draft_list_screen.dart';
import 'package:smartledger/features/draft/presentation/draft_review_screen.dart';
import 'package:smartledger/features/recurring/presentation/recurring_list_screen.dart';
import 'package:smartledger/features/report/presentation/category_report_screen.dart';
import 'package:smartledger/features/report/presentation/dashboard_screen.dart';
import 'package:smartledger/features/settings/presentation/ai_settings_screen.dart';
import 'package:smartledger/features/settings/presentation/ai_quality_screen.dart';
import 'package:smartledger/features/settings/presentation/settings_screen.dart';
import 'package:smartledger/features/transaction/presentation/transaction_form_screen.dart';
import 'package:smartledger/features/transaction/presentation/transaction_list_screen.dart';
import 'package:smartledger/features/wallet/presentation/wallet_list_screen.dart';

/// Tuyến theo §10.1 — M1.3 dựng 3 tuyến tab + form giao dịch; các tuyến còn
/// lại (capture, dashboard, budgets, …) mở rộng ở milestone tương ứng.
///
/// Thứ tự khai báo quan trọng: tuyến tường minh `/transactions/new` và
/// `/transactions/:id` đứng trước ShellRoute để không bị `/transactions` nuốt.
GoRouter buildRouter() {
  return GoRouter(
    initialLocation: '/transactions',
    routes: [
      GoRoute(
        path: '/transactions/new',
        builder: (context, state) =>
            TransactionFormScreen(initialNote: state.extra as String?),
      ),
      GoRoute(
        path: '/transactions/:id',
        builder: (context, state) =>
            TransactionFormScreen(transactionId: state.pathParameters['id']),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/transactions',
            builder: (context, state) => const TransactionListScreen(),
          ),
          GoRoute(
            path: '/capture/review/:draftId',
            builder: (context, state) =>
                DraftReviewScreen(draftId: state.pathParameters['draftId']!),
          ),
          GoRoute(
            path: '/capture',
            builder: (context, state) => const CaptureScreen(),
          ),
          GoRoute(
            path: '/drafts',
            builder: (context, state) => const DraftListScreen(),
          ),
          GoRoute(
            path: '/wallets',
            builder: (context, state) => const WalletListScreen(),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => const CategoryListScreen(),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/budgets',
            builder: (context, state) => const BudgetScreen(),
          ),
          // FR-SET-01: màn hình cài đặt (giao diện + link cài đặt AI).
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: '/recurring',
            builder: (context, state) => const RecurringListScreen(),
          ),
          // FR-SET-02: cấu hình địa chỉ/chế độ dịch vụ AI.
          GoRoute(
            path: '/settings/ai',
            builder: (context, state) => const AiSettingsScreen(),
          ),
          GoRoute(
            path: '/settings/ai-quality',
            builder: (context, state) => const AiQualityScreen(),
          ),
          GoRoute(
            path: '/reports/category/:id',
            builder: (context, state) => CategoryReportScreen(
              categoryId: state.pathParameters['id']!,
              month: state.uri.queryParameters['month'],
            ),
          ),
        ],
      ),
    ],
  );
}
