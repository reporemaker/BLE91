/* BLE91 çekirdeği. ollee-mip'in link.ld dosyasından uyarlandı (MIT, bkz. LICENSE.ollee-mip).
   0x08007000'e yüklenir; ST BLE_Ota bootloader'ı (0x08000000-0x08006FFF) hiç değişmez.
   0x140'ta, görüntünün son kelimesi olan sihirli sözcüğe (0x94448A29) işaretçi durur; boyut 8'in katıdır.
   RAM 0x20000010'dan başlar: bootloader'ın 0x20000000..2'deki istek baytları değişken olarak kullanılmaz.

   FLASH LENGTH çekirdeğin tavanıdır: çekirdek büyüyüp aşarsa bağlama hata verir.
   Üstü: modül yuvaları 0x08028000..0x08067FFF (16 x 16 KB, core/modapi.h), kalıcı depo 0x080BE000..
   RAM'in 0x20013000..0x20016FFF kısmı modüllerin RAM pencereleridir (16 x 1 KB): çekirdeğin RAM'i altında biter. */
MEMORY
{
  FLASH (rx) : ORIGIN = 0x08007000, LENGTH = 128K   /* 0x08007000..0x08026FFF: 32 sayfa */
  RAM   (rwx): ORIGIN = 0x20000010, LENGTH = 0x12FF0   /* 0x20013000'de biter; üstü modül RAM'i */
  NOINIT (rw): ORIGIN = 0x20017000, LENGTH = 0x8FE0    /* yeniden başlatmada korunur, pil çıkınca silinir; 0x2001FFF0'daki çalışma işaretinin altında */
  RAM_SHARED (rw) : ORIGIN = 0x20030000, LENGTH = 10K  /* SRAM2a: mailbox shared with the wireless core */
}
_estack = 0x20030000;
SECTIONS
{
  .isr_vector 0x08007000 :
  {
    KEEP(*(.isr_vector))
    . = 0x140;
    KEEP(*(.ota_tag_ptr))
  } > FLASH

  .text :
  {
    *(.text*) *(.rodata*)
    . = ALIGN(4);
  } > FLASH

  /* Faz 1 kafesi (svc.c): KAPI ve SVC saplamaları. Ayrıcalıksız modülün okuyup çalıştırabileceği tek çekirdek yeri;
     MPU bölge 2 olarak 256 bayt hizalı, 256 bayt. Bölgede başka çekirdek kodu/verisi kalmasın diye sonu da doldurulur. */
  .modshim ALIGN(256) :
  {
    _modshim_start = .;
    KEEP(*(.modshim.kapi))
    KEEP(*(.modshim.text))
    _modshim_end = .;
    . = ALIGN(256);
  } > FLASH
  ASSERT(_modshim_end - _modshim_start <= 256, ".modshim 256 baytı aşıyor: MPU bölge 2'ye sığmaz")
  ASSERT((_modshim_start & 0xFF) == 0, ".modshim 256 bayt hizalı değil")

  _sidata = LOADADDR(.data);
  .data :
  {
    . = ALIGN(4); _sdata = .;
    *(.data*)
    . = ALIGN(4); _edata = .;
  } > RAM AT > FLASH

  .bss (NOLOAD) :
  {
    . = ALIGN(4); __bss_start = .;
    *(.bss*) *(COMMON) *(BLE_DRIVER_CONTEXT) *(SYSTEM_DRIVER_CONTEXT)   /* ST transport-layer state: zeroed */
    . = ALIGN(4); __bss_end = .;
  } > RAM

  /* not cleared at start-up: the owner checks it (magic + checksum) */
  .noinit (NOLOAD) : { *(.noinit) } > NOINIT
  /* magic as the second word of the last 8-byte flash double-word */
  .ota_tag :
  {
    . = ALIGN(8);
    LONG(0xFFFFFFFF)
    _ota_magic = .;
    KEEP(*(.ota_tag))
  } > FLASH

  /* the wireless core finds the mailbox reference table at the start of SRAM2a */
  MAPPING_TABLE (NOLOAD) : { *(MAPPING_TABLE) } > RAM_SHARED
  MB_MEM1 (NOLOAD)       : { *(MB_MEM1) } > RAM_SHARED
  MB_MEM2 (NOLOAD)       : { _sMB_MEM2 = . ; *(MB_MEM2) ; _eMB_MEM2 = . ; } > RAM_SHARED

  /DISCARD/ : { *(.entry) }
}
