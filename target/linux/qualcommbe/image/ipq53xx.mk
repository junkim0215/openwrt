DTS_DIR := $(DTS_DIR)/qcom

define Build/fit-inline-rootfs
	rm -f $@.dtb $@.kernel
	cp $@ $@.kernel
	cp $(word 2,$(1)) $@.dtb
	cp $@.kernel $@
	$(call Build/fit-its,$(word 1,$(1)) $@.dtb with-rootfs)
	$(call Build/fit-image,$(word 1,$(1)) $@.dtb with-rootfs)
	kernel_size="$$(stat -c%s $@.kernel)"; \
	rootfs_offset="$$(grep -oba hsqs $@ | \
		awk -F: -v limit="$$kernel_size" '$$1 >= limit {print $$1; exit}')"; \
	[ -n "$$rootfs_offset" ] || { echo "Failed to locate SquashFS in $@"; exit 1; }; \
	pad="$$(( (4096 - ($$rootfs_offset % 4096)) % 4096 ))"; \
	cp $(word 2,$(1)) $@.dtb; \
	dd if=/dev/zero bs=1 count="$$pad" >> $@.dtb 2>/dev/null; \
	cp $@.kernel $@; \
	$(call Build/fit-its,$(word 1,$(1)) $@.dtb with-rootfs)
	$(call Build/fit-image,$(word 1,$(1)) $@.dtb with-rootfs)
	kernel_size="$$(stat -c%s $@.kernel)"; \
	rootfs_offset="$$(grep -oba hsqs $@ | \
		awk -F: -v limit="$$kernel_size" '$$1 >= limit {print $$1; exit}')"; \
	[ "$$(( $$rootfs_offset % 4096 ))" -eq 0 ] || { echo "SquashFS is misaligned in $@"; exit 1; }; \
	rm -f $@.dtb $@.kernel
endef

# UBI for the second stock slot (rootfs_1), in the layout the Xiaomi U-Boot
# expects: 0 = kernel (FIT), 1 = ubi_rootfs (squashfs), 2 = rootfs_data.
define Build/xiaomi-be6500-ubi
	rm -f $@.ubicfg $@.ubi
	rootsize="$$(( ( $$(stat -c%s $(IMAGE_ROOTFS)) + 1023 ) / 1024 * 1024 ))"; \
	printf '%s\n' \
		'[kernel]' 'mode=ubi' 'vol_id=0' 'vol_type=dynamic' 'vol_name=kernel' \
		'image=$(IMAGE_KERNEL)' \
		'[ubi_rootfs]' 'mode=ubi' 'vol_id=1' 'vol_type=dynamic' 'vol_name=ubi_rootfs' \
		'image=$(IMAGE_ROOTFS)' "vol_size=$$rootsize" \
		'[rootfs_data]' 'mode=ubi' 'vol_id=2' 'vol_type=dynamic' 'vol_name=rootfs_data' \
		'vol_size=1MiB' 'vol_flags=autoresize' > $@.ubicfg
	cat $@.ubicfg
	ubinize $(if $(SOURCE_DATE_EPOCH),-Q $(SOURCE_DATE_EPOCH)) -o $@.ubi \
		-p $(BLOCKSIZE:%k=%KiB) -m $(PAGESIZE) -s $(SUBPAGESIZE) \
		-O $(VID_HDR_OFFSET) $@.ubicfg
	cat $@.ubi >> $@
	rm -f $@.ubicfg $@.ubi
endef

define Device/xiaomi_be6500
	$(call Device/FitImageLzma)
	DEVICE_VENDOR := Xiaomi
	DEVICE_MODEL := BE6500
	DEVICE_DTS := ipq5312-xiaomi-be6500
	SOC := ipq5312
	DEVICE_PACKAGES := kmod-ath12k ath12k-firmware-qcn9274 ath12k-board-xiaomi-be6500 \
		kmod-qrtr-smd
	BLOCKSIZE := 128k
	PAGESIZE := 2048
	SUBPAGESIZE := 2048
	VID_HDR_OFFSET := 2048
	# rootfs_1 (mtd20), 0x2a00000
	IMAGE_SIZE := 43008k
	IMAGES := factory.ubi sysupgrade.bin
	IMAGE/factory.ubi := xiaomi-be6500-ubi | check-size
	IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
endef
TARGET_DEVICES += xiaomi_be6500
