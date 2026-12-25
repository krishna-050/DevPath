import 'package:dev_path/Widgets/global_ai_button.dart';
import 'package:dev_path/app/theme/app_color.dart';
import 'package:dev_path/controller/progress_controller.dart';
import 'package:dev_path/controller/saved_controller.dart';
import 'package:dev_path/data/roadmap_data.dart';
import 'package:dev_path/screens/home_screen.dart';
import 'package:dev_path/screens/explore_screen.dart';
import 'package:dev_path/screens/personal_ai_screen.dart';
import 'package:dev_path/screens/profile_screen.dart';
import 'package:dev_path/screens/saved_screen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:dev_path/services/app_update_service.dart';
import 'package:dev_path/Widgets/update_dialog.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  @override
  void initState() {
    super.initState();

    final savedController = Get.isRegistered<SavedController>()
        ? Get.find<SavedController>()
        : Get.put(SavedController(), permanent: true);

    // Restore saved roadmaps from local storage
    savedController.loadSavedRoadmaps(RoadmapData.roadmaps);
    Get.put(ProgressController(), permanent: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForUpdate();
    });
  }
  Future<void> _checkForUpdate() async {
    final service = AppUpdateService();
    final updateAvailable = await service.isUpdateAvailable();

    if (!mounted || !updateAvailable) return;
    if (Get.isDialogOpen == true) return;

    await showUpdateDialog(service);
  }

  int _currentIndex = 0;
  final GlobalKey<ProfileScreenState> _profileKey =
      GlobalKey<ProfileScreenState>();

  late final List<Widget> _screens = [
    HomeScreen(onExploreTap: _goToExplore),
    ExploreScreen(),
    SavedScreen(),
    ProfileScreen(key: _profileKey),
  ];
  void _goToExplore() {
    setState(() {
      _currentIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBgColor = isDark ? AppColor.darkSurface : AppColor.surface;
    final unselectedColor = isDark
        ? AppColor.darkTextSecondary
        : AppColor.textSecondary;

    return Scaffold(
      floatingActionButton: GlobalAIButton(
        onPressed: () {
          Get.to(() => PersonalAiScreen());
          // Later AI Chat Screen open karenge
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: navBgColor,
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.2)
                  : AppColor.textPrimary.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Theme(
          data: Theme.of(context).copyWith(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
          ),
          child: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              if (_currentIndex == index) return;

              if (index == 3) {
                _profileKey.currentState?.refreshProfile();
              }

              setState(() {
                _currentIndex = index;
              });
            },
            type: BottomNavigationBarType.fixed,
            backgroundColor: navBgColor,
            selectedItemColor: AppColor.primary,
            unselectedItemColor: unselectedColor,
            selectedFontSize: 12,
            unselectedFontSize: 12,
            selectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.bold,
              height: 1.5,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w500,
              height: 1.5,
            ),
            elevation: 0,
            items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.explore_outlined),
              activeIcon: Icon(Icons.explore_rounded),
              label: 'Explore',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.bookmark_outline_rounded),
              activeIcon: Icon(Icons.bookmark_rounded),
              label: 'Saved',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    ),
    );
  }
}
