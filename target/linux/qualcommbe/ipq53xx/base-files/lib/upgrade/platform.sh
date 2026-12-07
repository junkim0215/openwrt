PART_NAME=firmware
REQUIRE_IMAGE_METADATA=1

RAMFS_COPY_BIN='fw_printenv fw_setenv'
RAMFS_COPY_DATA='/etc/fw_env.config /var/lock/fw_printenv.lock'

platform_check_image() {
	return 0
}

platform_do_upgrade() {
	case "$(board_name)" in
	xiaomi,be6500)
		# OpenWrt lives only in the second slot (rootfs_1). The stock
		# slot (rootfs) is never attached or written.
		CI_UBIPART="rootfs_1"
		CI_KERNPART="kernel"
		CI_ROOTPART="ubi_rootfs"
		nand_do_upgrade "$1"
		;;
	*)
		default_do_upgrade "$1"
		;;
	esac
}
