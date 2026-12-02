# SPDX-License-Identifier: GPL-2.0-or-later

include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/kernel.mk

PKG_NAME:=rtl8372n_dsa
PKG_RELEASE:=1

PKG_SOURCE_URL:=https://github.com/airjinkela/rtl837x-dsa-driver
PKG_SOURCE_PROTO:=git
PKG_SOURCE_DATE:=2026-12-01
PKG_SOURCE_VERSION:=2dbe7e8b2cd4a2f89184e11bf81c535cfa758bf1
PKG_MIRROR_HASH:=53b3d055c55aba424ccf68f27a47db4cf66b0c5c637c0834b0cb5d229f8d8a50

PKG_LICENSE:=GPL-2.0-or-later
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=StarField Xu (air_jinkela@163.com)

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk

define KernelPackage/$(PKG_NAME)
  SUBMENU:=Network Devices
  TITLE:=Realtek RTL8372N DSA switch driver
  DEPENDS:=@TARGET_mediatek_filogic
  FILES:=$(PKG_BUILD_DIR)/src/rtl8372n_dsa.ko
  AUTOLOAD:=$(call AutoLoad,42,rtl8372n_dsa,1)
  KCONFIG:= \
    CONFIG_NET_DSA_TAG_RTL8_4=y \
    CONFIG_NET_DSA_TAG_MXL_862XX_8021Q=y
endef

define Build/Compile
	+$(KERNEL_MAKE) $(PKG_JOBS) \
		M="$(PKG_BUILD_DIR)/src" \
		EXTRA_CFLAGS="$(EXTRA_CFLAGS)" \
		CONFIG_RTL8372N_DSA=m \
		CONFIG_RTL8372N_DSA_DEBUG=n \
		modules
endef

$(eval $(call KernelPackage,$(PKG_NAME)))
