export THEOS_PACKAGE_SCHEME = rootless
export ARCHS = arm64
TARGET := iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = SysLocSim

SysLocSim_FILES = main.m AppDelegate.m CoordTransform.m SimStorageManager.m BackgroundKeepAliveManager.m LocationSimEngine.m GPXRouteParser.m RouteSimEngine.m GeminiUIKit.m SmartRouteGenerator.m GeminiRouteToolsSheet.m GeminiModalSheets.m PlaceSearchSheet.m JoystickOverlayView.m SimDiagnosticsSheet.m SinglePointConfigSheet.m FastTileMapView.m MainViewController.m
SysLocSim_FRAMEWORKS = UIKit Foundation CoreLocation MapKit CoreImage QuartzCore AVFoundation
SysLocSim_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
SysLocSim_LDFLAGS = $(EXTRA_LDFLAGS)
SysLocSim_CODESIGN_FLAGS = -Sentitlements.plist -Icom.research.syslocsim

include $(THEOS_MAKE_PATH)/application.mk
