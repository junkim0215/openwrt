# SPDX-License-Identifier: GPL-2.0-only
#
# Board data (board-2.bin) for the two ath12k radios of the Xiaomi BE6500,
# until it is available from the qca-wireless repository (ipq-wifi).

include $(TOPDIR)/rules.mk

PKG_NAME:=ath12k-board-xiaomi-be6500
PKG_RELEASE:=1
PKG_FLAGS:=nonshared

include $(INCLUDE_DIR)/package.mk

define Package/ath12k-board-xiaomi-be6500
  SECTION:=firmware
  CATEGORY:=Firmware
  SUBMENU:=ath10k Board-Specific Overrides
  TITLE:=ath12k board data for the Xiaomi BE6500
  DEPENDS:=@TARGET_qualcommbe_ipq53xx +ath12k-firmware-qcn9274
endef

define Package/ath12k-board-xiaomi-be6500/description
 board-2.bin files for the IPQ5312 (2.4 GHz) and QCN6224 (5 GHz) radios of
 the Xiaomi BE6500, made from the board data of the stock firmware. The
 QCN9274 file replaces the one of ath12k-firmware-qcn9274.
endef

define Build/Compile
endef

define Package/ath12k-board-xiaomi-be6500/install-overlay
	$(INSTALL_DIR) $(1)/lib/firmware/ath12k/IPQ5332/hw1.0
	$(INSTALL_DATA) ./files/board-2.bin.IPQ5332-hw1.0 \
		$(1)/lib/firmware/ath12k/IPQ5332/hw1.0/board-2.bin
	$(INSTALL_DIR) $(1)/lib/firmware/ath12k/QCN9274/hw2.0
	$(INSTALL_DATA) ./files/board-2.bin.QCN9274-hw2.0 \
		$(1)/lib/firmware/ath12k/QCN9274/hw2.0/board-2.bin
endef

$(eval $(call BuildPackage,ath12k-board-xiaomi-be6500))
