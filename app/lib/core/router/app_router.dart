import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/characters/presentation/characters_page.dart';
import '../../features/imports/presentation/imports_page.dart';
import '../../features/products/presentation/products_page.dart';
import '../../features/projects/presentation/pages/audio_and_render_stage.dart';
import '../../features/projects/presentation/pages/keyframes_and_clips_stage.dart';
import '../../features/projects/presentation/pages/new_project_page.dart';
import '../../features/projects/presentation/pages/project_workspace.dart';
import '../../features/projects/presentation/pages/projects_page.dart';
import '../../features/projects/presentation/pages/script_stage.dart';
import '../../features/projects/presentation/providers.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/setup/presentation/setup_page.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_shell.dart';
import '../widgets/app_widgets.dart';

CustomTransitionPage<T> _fadeSlidePage<T>({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<T>(
    key: key,
    transitionDuration: AppMotion.slow,
    reverseTransitionDuration: AppMotion.base,
    child: child,
    transitionsBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: AppMotion.curve);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/projects',
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: AppColors.obsidian,
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: 'Halaman tidak ditemukan',
        description: 'Route "${state.uri}" tidak tersedia.',
        actionLabel: 'Kembali ke Proyek',
        onAction: () => context.go('/projects'),
      ),
    ),
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, __) => '/projects',
      ),
      GoRoute(
        path: '/setup',
        pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const SetupPage()),
      ),
      GoRoute(
        path: '/projects/new',
        pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const NewProjectPage()),
      ),
      GoRoute(
        path: '/characters/:characterId',
        pageBuilder: (ctx, st) => _fadeSlidePage(
          key: st.pageKey,
          child: CharacterDetailPage(characterId: st.pathParameters['characterId']!),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return Consumer(
            builder: (context, ref, _) {
              final imports = ref.watch(importsListProvider).asData?.value ?? [];
              final newCount = imports.where((i) => i.status == 'new').length;
              return AppShell(
                navigationShell: navigationShell,
                pendingImportsCount: newCount,
              );
            },
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/projects',
                pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const ProjectsPage()),
                routes: [
                  ShellRoute(
                    builder: (ctx, state, child) {
                      final projectId = state.pathParameters['projectId']!;
                      final segments = state.uri.pathSegments;
                      final stage = segments.isNotEmpty ? segments.last : 'script';
                      return ProjectWorkspace(
                        projectId: projectId,
                        currentStage: stage,
                        child: child,
                      );
                    },
                    routes: [
                      GoRoute(
                        path: ':projectId/script',
                        pageBuilder: (ctx, st) => _fadeSlidePage(
                          key: st.pageKey,
                          child: ScriptStage(projectId: st.pathParameters['projectId']!),
                        ),
                      ),
                      GoRoute(
                        path: ':projectId/keyframes',
                        pageBuilder: (ctx, st) => _fadeSlidePage(
                          key: st.pageKey,
                          child: AssetWorkflowStage(
                            projectId: st.pathParameters['projectId']!,
                            kind: 'keyframe',
                          ),
                        ),
                      ),
                      GoRoute(
                        path: ':projectId/clips',
                        pageBuilder: (ctx, st) => _fadeSlidePage(
                          key: st.pageKey,
                          child: AssetWorkflowStage(
                            projectId: st.pathParameters['projectId']!,
                            kind: 'clip',
                          ),
                        ),
                      ),
                      GoRoute(
                        path: ':projectId/audio',
                        pageBuilder: (ctx, st) => _fadeSlidePage(
                          key: st.pageKey,
                          child: EditorTimelineStage(
                            projectId: st.pathParameters['projectId']!,
                            isRenderMode: false,
                          ),
                        ),
                      ),
                      GoRoute(
                        path: ':projectId/render',
                        pageBuilder: (ctx, st) => _fadeSlidePage(
                          key: st.pageKey,
                          child: EditorTimelineStage(
                            projectId: st.pathParameters['projectId']!,
                            isRenderMode: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/characters',
                pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const CharactersPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/products',
                pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const ProductsPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/imports',
                pageBuilder: (ctx, st) => _fadeSlidePage(key: st.pageKey, child: const ImportsPage()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                redirect: (_, __) => '/settings/general',
              ),
              GoRoute(
                path: '/settings/:section',
                pageBuilder: (ctx, st) => _fadeSlidePage(
                  key: st.pageKey,
                  child: SettingsPage(section: st.pathParameters['section'] ?? 'general'),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
