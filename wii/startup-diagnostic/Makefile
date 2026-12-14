#!/usr/bin/make -f

ifeq ($(strip $(DEVKITPRO)),)
$(error "Please set DEVKITPRO to your devkitPro installation")
endif
ifeq ($(strip $(DEVKITPPC)),)
$(error "Please set DEVKITPPC to your devkitPPC installation")
endif

include $(DEVKITPRO)/libogc-mod/wii_rules

TARGET   := startup-diagnostic
BUILD    := build
SOURCES  := source
INCLUDES :=

CFLAGS  = -Wall $(MACHDEP) $(INCLUDE) -O0 -g
LDFLAGS = -g $(MACHDEP) -Wl,-Map,$(notdir $@).map \
	-Wl,-e,_start -Wl,-u,_start \
	-Wl,--defsym=__stack_end=__bss_end \
	-Wl,--defsym=__stack_addr=__bss_end+0x80000 \
	-Wl,--defsym=__intrstack_end=__bss_end+0x80000 \
	-Wl,--defsym=__intrstack_addr=__bss_end+0x84000 \
	-Wl,--defsym=__Arena1Lo=__bss_end+0x84000 \
	-Wl,--defsym=__Arena1Hi=0x817FEFF0 \
	-Wl,--defsym=__gxregs=0x817FF000 \
	-Wl,--defsym=__end__=__bss_end+0x84000
LIBS := -logc -lm

ifneq ($(BUILD),$(notdir $(CURDIR)))

export OUTPUT := $(CURDIR)/bin/$(TARGET)
export VPATH := $(foreach dir,$(SOURCES),$(CURDIR)/$(dir))
export DEPSDIR := $(CURDIR)/$(BUILD)
export CFILES := $(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.c)))
export OFILES := $(CFILES:.c=.o)
# Use the compiler driver for linking so Wii -m* options are handled by GCC.
export LD := $(CC)
export INCLUDE := $(foreach dir,$(INCLUDES),-I$(CURDIR)/$(dir)) \
	-I$(LIBOGC_INC) -I$(BUILD)
export LIBPATHS := -L$(LIBOGC_LIB) $(foreach dir,$(PORTLIBS),-L$(dir)/lib)

.PHONY: all $(BUILD) clean
all: $(BUILD)

$(BUILD):
	@mkdir -p $@ bin
	@$(MAKE) --no-print-directory -C $@ -f $(CURDIR)/Makefile

clean:
	rm -rf $(BUILD) bin

else

DEPENDS := $(OFILES:.o=.d)

$(OUTPUT).dol: $(OUTPUT).elf

$(OUTPUT).elf: $(OFILES)

-include $(DEPENDS)

endif
