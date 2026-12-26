TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = RichManLite

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = RichManCurrencyMod

RichManCurrencyMod_FILES = src/RichManCurrencyMod.m
RichManCurrencyMod_CFLAGS = -fobjc-arc -O2 -Wall
RichManCurrencyMod_FRAMEWORKS = Foundation UIKit CoreGraphics QuartzCore
RichManCurrencyMod_EXTRA_FRAMEWORKS =

include $(THEOS_MAKE_PATH)/tweak.mk
