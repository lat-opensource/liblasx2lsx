# SPDX-License-Identifier: GPL-2.0-only
KVER ?= $(shell uname -r)
KDIR ?= /lib/modules/$(KVER)/build
PWD  := $(shell pwd)

# CC/AS/WORLD_CFLAGS 由顶层 Makefile 透传，使 rt 模块与库使用同一世界；
# 未传递时由 rt/Makefile 自己按本机判断。
RT_MAKEVARS = CC='$(CC)' AS='$(AS)' WORLD_CFLAGS='$(WORLD_CFLAGS)'

.PHONY: all modules rt-blob clean

all: modules

rt-blob:
	@if [ -d "$(PWD)/rt" ]; then \
		$(MAKE) -C "$(PWD)/rt" $(RT_MAKEVARS); \
	elif [ ! -f "$(PWD)/lasx_rt.bin" ] || [ ! -f "$(PWD)/lasx_rt_meta.h" ]; then \
		echo "Error: lasx_rt.bin / lasx_rt_meta.h missing in $(PWD)"; exit 1; \
	fi

lasx_rt.bin lasx_rt_meta.h:
	$(MAKE) rt-blob

modules: lasx_rt.bin lasx_rt_meta.h
	unset ARCH; $(MAKE) -C $(KDIR) M=$(PWD) modules

clean:
	@if [ -d "$(KDIR)" ]; then \
		unset ARCH; $(MAKE) -C $(KDIR) M=$(PWD) clean; \
	else \
		rm -f *.o *.ko *.mod *.mod.c *.symvers *.order .*.cmd; \
	fi
	@if [ -d "$(PWD)/rt" ]; then \
		$(MAKE) -C "$(PWD)/rt" clean; \
	fi
