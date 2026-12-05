import 'package:go_router/go_router.dart';
import 'package:smartledger/core/widgets/app_shell.dart';
import 'package:smartledger/features/category/presentation/category_list_screen.dart';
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
        builder: (context, state) => const TransactionFormScreen(),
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
            path: '/wallets',
            builder: (context, state) => const WalletListScreen(),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => const CategoryListScreen(),
          ),
        ],
      ),
    ],
  );
}
