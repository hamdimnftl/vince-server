# Redmi 5 Plus (vince) → 7/24 küçük sunucu

> **Beta:** tek bir cihazda geliştirildi; sıfırdan kurulum henüz baştan sona denenmedi.

[English](README.en.md)

Eski telefonu postmarketOS/Nura ile ekransız (CLI) bir sunucuya çevirir.

**Özellikler:** şarj sınırı (%40–60), web paneli (pil, sistem, dosyalar, WiFi, Bluetooth, mobil veri, Docker), ntfy bildirimleri, isteğe bağlı ekran klavyesi ve deneysel overclock.

## Riskler (önce okuyun)
- **Telefondaki her şey silinir.** Bootloader kilidi açık olmalı. Sorumluluk size aittir.
- Yalnızca **vince** için. Tek bir cihazda geliştirildi; farklı ekran paneli olan cihazlarda dokunmatik çalışmayabilir.
- Panel root yetkilidir ve şifresiz `http` kullanır. **İnternete açmayın** (tünel, port yönlendirme yok). Dışarıdan erişim için Tailscale kullanın.
- Şarj sınırı yazılımdır; telefon kapalıyken çalışmaz. Şişmiş pil kullanmayın.
- Overclock deneyseldir. Kazanç yaklaşık %8'tir.

## 0. Yedek
MIUI'deyken (root ile) `boot`, `recovery`, `persist`, `modemst1`, `modemst2`, `fsg` bölümlerini bilgisayara alın ve model için MIUI fastboot ROM'unu indirin. Yedekler IMEI içerir, paylaşmayın.

## 1. Kernel (şarj yaması) ve sistem — Linux bilgisayarda
[pmbootstrap](https://docs.nura.eco/pmbootstrap/main/installation.html) kurun. `pmbootstrap init`: kanal `v26.12` (ya da o tarihteki güncel kararlı sürüm), vendor `qcom`, device `msm8953`, arayüz `console`, servis yöneticisi `openrc`.

Yama: [hhaa12321/mi5x-charge-control](https://github.com/hhaa12321/mi5x-charge-control) (`kernel/patches`).
1. `.patch` dosyasını `device/community/linux-postmarketos-qcom-msm8953/` içine kopyalayın.
2. `APKBUILD`'de dosya adını `source=` listesine ekleyin ve `pkgrel` değerini 1 artırın.
3. Derleyin:

```sh
pmbootstrap checksum linux-postmarketos-qcom-msm8953
pmbootstrap build --force --arch aarch64 linux-postmarketos-qcom-msm8953
pmbootstrap install --add openssh,nano,docker
```

Telefon fastboot'tayken `pmbootstrap flasher flash_lk2nd`, `fastboot reboot`, açılırken **ses kısmayı** basılı tutun, sonra:

```sh
pmbootstrap flasher flash_rootfs --partition userdata
fastboot reboot
```

## 2. İlk bağlantı (USB kablosu)
```sh
ssh KULLANICI@172.16.42.1
nmcli --ask device wifi connect "AG_ADI"   # yetki isterse parolanızı girin
```
Kurulumdan sonra kernel sürümünüzde yama yoksa, derlenen `.apk`'yi `scp` ile atıp:
```sh
pkexec apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-*.apk
pkexec reboot
```

## 3. Sunucuyu kurun
**Root gerekir.** Betik normal kullanıcıyla çalışmaz. `pkexec sh` yazıp parolanızı girin; satır başı `#` olunca devam edin (`sudo` bazı kurulumlarda parolayı kabul etmeyebilir).

**Hazır kernel:** Releases sayfasındaki yamalı `.apk` dosyasını betikle aynı klasöre atarsanız, yama yoksa betik kurmayı teklif eder. Yeniden başlatıp betiği bir daha çalıştırın. Bu durumda 1. adımdaki derleme gerekmez, `pmbootstrap install` ve flash yine gerekir.

Bilgisayarda: `scp vince-sunucu-kur.sh KULLANICI@172.16.42.1:`
Telefonda:
```sh
pkexec sh
sh /home/KULLANICI/vince-sunucu-kur.sh
reboot
```
Betik sorular sorar (`e` = evet, Enter = hayır) ve sonunda panel adresini yazar. Panel parolası en az 4 karakterdir; panel root yetkili olduğu için daha uzunu önerilir.

**Panel açılmıyorsa:** güvenlik duvarı kuralı kurulum anındaki ağa göre yazılır. Ağ ya da router değiştiyse betiği yeniden çalıştırın. Adresi öğrenmek için `ip -4 addr show wlan0`. Güvenlik duvarını komple kapatmayın, `nft flush` kullanmayın (SSH erişiminiz kesilir).

**Bildirimler:** betiğin yazdığı `vince-...` konusuna ntfy uygulamasında abone olun. Her kurulumda rastgele üretilir; paylaşmayın.

## SIM kart ve Bluetooth
**SIM sonradan takıldıysa:** panel → **Bağlantılar → Mobil veri → SIM'i yeniden tanıt (Re-detect SIM)**. Yaklaşık 1 dakika sürer, sonra **Veriyi aç**.

- Varsayılan APN `internet`. Operatörünüz farklıysa panelden değiştirin.
- **PIN kilidini SIM'i takmadan önce kapatın**, panelde PIN girişi yoktur.
- Arama ve SMS panelde yoktur. Mobil veri tek operatör ve eSIM adaptörüyle denendi.
- Bluetooth: tarama, eşleştirme ve bağlanma vardır; gerçek cihazlarla denenmedi. Parola girmek isteyen klavyeler eşleşmeyebilir.

## Güncelleme
`apk upgrade` kernele dokunmaz (betik sabitler). Sonrasında overclock kullanıyorsanız `/usr/local/bin/oc-uygula` çalıştırıp yeniden başlatın.

## Sorun giderme
- WiFi yoksa USB ile `ssh KULLANICI@172.16.42.1`.
- SIM sonradan takıldıysa panelde **SIM'i yeniden tanıt**.
- Yapay zekâdan yardım alırken bu dosyayı verin; çıktılardaki IMEI, ntfy konusu ve token'ları silin.

## Teşekkür
Şarj yaması: hhaa12321. Sistem: postmarketOS/Nura ve msm8953-mainline.
