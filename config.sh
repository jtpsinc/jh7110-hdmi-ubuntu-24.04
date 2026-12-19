#!/bin/bash
# Kernel options applied on top of Ubuntu's own kernel config.
# Run from the kernel source directory:  ./config.sh .config   (then: make olddefconfig)
set -euo pipefail
C=${1:-.config}
cfg() { scripts/config --file "$C" "$@"; }

# Version suffix, and drop Canonical's certificate files (they are not in the kernel tree;
# modules are signed with a key generated during the build instead)
cfg --set-str LOCALVERSION "-jh7110hdmi" --disable LOCALVERSION_AUTO \
    --set-str SYSTEM_TRUSTED_KEYS "" --set-str SYSTEM_REVOCATION_KEYS ""

# No debug info: a much faster build and much smaller packages
cfg --disable DEBUG_INFO --disable DEBUG_INFO_DWARF5 --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT \
    --disable DEBUG_INFO_BTF --disable DEBUG_INFO_BTF_MODULES --enable DEBUG_INFO_NONE

# Hardware a VisionFive 2 is very unlikely to have (PCIe graphics cards, data-centre network and
# storage adapters, InfiniBand, digital TV tuners) and staging drivers: saves build time
for o in DRM_AMDGPU DRM_RADEON DRM_NOUVEAU INFINIBAND STAGING MEDIA_DIGITAL_TV_SUPPORT \
         NET_VENDOR_MELLANOX NET_VENDOR_CHELSIO NET_VENDOR_QLOGIC NET_VENDOR_CAVIUM NET_VENDOR_HUAWEI \
         NET_VENDOR_NETRONOME NET_VENDOR_SOLARFLARE NET_VENDOR_PENSANDO NET_VENDOR_EMULEX \
         NET_VENDOR_MICROSOFT NET_VENDOR_FUNGIBLE ICE I40E IAVF IXGBE IXGBEVF IDPF FM10K \
         SCSI_LPFC SCSI_QLA_FC SCSI_QLA_ISCSI SCSI_BFA SCSI_MPT3SAS MEGARAID_SAS SCSI_SMARTPQI \
         LIBFCOE FCOE SCSI_FC_ATTRS NVME_FC NVME_TARGET_FC; do
  cfg --disable "$o"
done

# The JH7110 display path, built into the kernel (the series author reports PHY hangs when the
# HDMI bridge is a module that loads after the PHY)
cfg --enable CLK_STARFIVE_JH7110_VOUT --enable DRM_VERISILICON_DC --enable DRM_STARFIVE_JH7110_INNO_HDMI \
    --enable PHY_STARFIVE_JH7110_INNO_HDMI --enable SOC_STARFIVE_JH7110_HDMI_SUBSYSTEM \
    --enable SOC_STARFIVE_JH7110_VOUT_SUBSYSTEM --enable DRM_FBDEV_EMULATION --enable FRAMEBUFFER_CONSOLE

# Ubuntu's initramfs loads raid456, which loads async_tx. With ASYNC_TX_DMA, async_tx claims every
# shareable DMA channel at load time (dmaengine_get), so the I2S and PWM-DAC sound drivers and the
# crypto engine get none and never probe. Without it, RAID parity is computed by the CPU, as it
# already is on this board, which has no DMA engine that offloads it.
cfg --disable ASYNC_TX_DMA
