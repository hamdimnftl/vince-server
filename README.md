# Redmi 5 Plus (vince) → 7/24 Küçük Sunucu

> **Beta:** Tek bir cihazda geliştirildi. Sıfırdan kurulum henüz baştan sona test edilmedi.

**[English README](README.en.md)**

Eski bir telefonu postmarketOS/Nura ile ekransız (CLI) sunucuya çevirir; üstüne 7/24 kullanım için şarj sınırı servisi, web paneli, ntfy alarmları ve tek betikle otomatik kurulum ekler.

**Özellikler:** Şarj sınırı (%40–60), Türkçe/İngilizce web paneli (pil, sistem, dosyalar, WiFi, Bluetooth, mobil veri, Docker), ntfy bildirimleri, isteğe bağlı sanal klavye ve deneysel overclock.

## Riskler (önce okuyun)

- **Yalnızca ekransız (headless / CLI) kurulumlar içindir.** Masaüstü/GUI kurulu bir postmarketOS'ta bu betiğe gerek yoktur; panel, sanal klavye ve ekran kontrolü çakışabilir veya anlamsız olur.
- **Telefondaki tüm veriler silinir.** Bootloader kilidi açık olmalıdır. İşlemler kendi sorumluluğunuzdadır.
- Yalnızca **vince** içindir. Farklı ekran panellerinde dokunmatik çalışmayabilir.
- Panel root yetkilidir ve şifrelenmemiş `http` kullanır. **Doğrudan internete açmayın; port yönlendirmesi yapmayın.** Uzaktan erişim için güvenli yapılandırılmış Tailscale kullanın.
- Şarj sınırı yazılımsaldır; telefon kapalıyken çalışmaz. Şişmiş pil kullanmayın.
- Overclock deneyseldir; bildirilen kazanç yaklaşık %8'dir.

<table>
  <tr>
    <td><a href="https://github.com/user-attachments/assets/815b2497-d957-4b7a-b718-f8d882a70dd8"><img src="https://github.com/user-attachments/assets/815b2497-d957-4b7a-b718-f8d882a70dd8" width="200" alt="Panel 1"></a></td>
    <td><a href="https://github.com/user-attachments/assets/ce504cc0-19a9-4c30-ad22-85f7453493f8"><img src="https://github.com/user-attachments/assets/ce504cc0-19a9-4c30-ad22-85f7453493f8" width="200" alt="Panel 2"></a></td>
    <td><a href="https://github.com/user-attachments/assets/96419330-d881-4ea4-bf9e-d0ab05e1a64d"><img src="https://github.com/user-attachments/assets/96419330-d881-4ea4-bf9e-d0ab05e1a64d" width="200" alt="Panel 3"></a></td>
    <td><a href="https://github.com/user-attachments/assets/1f1ec0a5-9cbc-437a-8fe6-2ddc076ff61a"><img src="https://github.com/user-attachments/assets/1f1ec0a5-9cbc-437a-8fe6-2ddc076ff61a" width="200" alt="Panel 4"></a></td>
    <td><a href="https://github.com/user-attachments/assets/efe09eed-da46-4fde-85b3-0803be2c4361"><img src="https://github.com/user-attachments/assets/efe09eed-da46-4fde-85b3-0803be2c4361" width="200" alt="Panel 5"></a></td>
  </tr>
</table>


## 0. Yedekleme

MIUI'deyken (root ile) `boot`, `recovery`, `persist`, `modemst1`, `modemst2`, `fsg` bölümlerini bilgisayara yedekleyin. Modele uygun MIUI fastboot ROM'unu indirin. Yedekler IMEI içerebilir; paylaşmayın.

## 1. Kernel (şarj yaması) ve sistem: Linux bilgisayarda

`pmbootstrap` kurun ve `pmbootstrap init` çalıştırın. Kanal: `v26.12` (veya sunulan güncel kararlı sürüm); vendor: `qcom`; device: `msm8953`; arayüz: `console`; servis yöneticisi: `openrc`.

Yama: `hhaa12321/mi5x-charge-control` projesindeki `kernel/patches` dizini.

1. `.patch` dosyasını `device/community/linux-postmarketos-qcom-msm8953/` içine kopyalayın.
2. `APKBUILD` dosyasında yama adını `source=` listesine ekleyin ve `pkgrel` değerini 1 artırın.
3. Derleyin ve sistemi hazırlayın:

```sh
pmbootstrap checksum linux-postmarketos-qcom-msm8953
pmbootstrap build --force --arch aarch64 linux-postmarketos-qcom-msm8953
pmbootstrap install --add openssh,nano,docker
```

4. Telefon fastboot modundayken (bilgisayarda):

```sh
pmbootstrap flasher flash_lk2nd
fastboot reboot
```

Açılışta ses kısma tuşunu basılı tutun. Ardından:

```sh
pmbootstrap flasher flash_rootfs --partition userdata
fastboot reboot
```

> `flash_lk2nd` komutu sürüme göre değişebilir. Çalışmazsa doğru cihazla uyumlu `lk2nd.img` dosyasını doğruladıktan sonra alternatif olarak `fastboot flash boot lk2nd.img` kullanılabilir. Yanlış imajı flaşlamayın.

### 1b. Hazır kernel ile hızlı yol (derleme yok)

Kernel derlemek istemiyorsanız projenin **Releases** bölümündeki yamalı `.apk` paketini kullanın. Bu yöntem 1. bölümdeki yama ve derlemeyi atlar.

1. `pmbootstrap init` yapın (`v26.12`, `qcom`, `msm8953`, `console`, `openrc`).
2. Stok kernel ile kurulum imajını hazırlayın:

   ```sh
   pmbootstrap install --add openssh,nano,docker
   ```

3. Telefon fastboot modundayken:

   ```sh
   pmbootstrap flasher flash_lk2nd
   fastboot reboot
   ```

   Açılışta ses kısma tuşunu basılı tutun; sonra:

   ```sh
   pmbootstrap flasher flash_rootfs --partition userdata
   fastboot reboot
   ```

4. USB üzerinden bağlanın:

   ```sh
   ssh KULLANICI@172.16.42.1
   ```

5. Bilgisayardan indirdiğiniz paketi telefona kopyalayın:

   ```sh
   scp linux-postmarketos-qcom-msm8953-7.1.3-r5.apk KULLANICI@172.16.42.1:
   ```

6. Telefonda root kabuğuna geçip paketi kurun:

   ```sh
   pkexec sh
   apk add --allow-untrusted /home/KULLANICI/linux-postmarketos-qcom-msm8953-7.1.3-r5.apk
   reboot
   ```

7. Açıldıktan sonra **3. Sunucuyu kurun** bölümüne geçin. Betik yamayı algılarsa `.apk` istemez.

> Paket adı örnektir; Releases'teki gerçek dosya adıyla eşleşmelidir. `--allow-untrusted` yalnızca kaynağını doğruladığınız paketlerde kullanılmalıdır.

## 2. İlk bağlantı (USB)

```sh
ssh KULLANICI@172.16.42.1
pkexec nmcli --ask device wifi connect "AG_ADI"
```

`nmcli` "Insufficient privileges" derse `pkexec` veya `sudo` kullanın.

1. bölümde derlediğiniz kernelin yaması eksikse oluşturduğunuz `.apk` dosyasını `scp` ile aktarın. Telefonda paketin bulunduğu dizinden

```sh
pkexec apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-*.apk
pkexec reboot
```

## 3. Sunucuyu kurun

Betik root gerektirir. Hazır kernel kullandıysanız önce **1b** bölümünü tamamlayın.

Bilgisayarda:

```sh
scp vince-sunucu-kur.sh KULLANICI@172.16.42.1:
```

Telefonda:

```sh
pkexec sh
sh /home/KULLANICI/vince-sunucu-kur.sh
reboot
```

`pkexec sh` sonrasında parolanızı girin; `#` istemini gördüğünüzde devam edin. Betik sorularında `e` = evet, Enter = hayır. Panel adresi kurulum sonunda gösterilir.

### 🌐 Web paneline erişim

Kurulum tamamlandığında betik, panel adresini ve kullanıcı adını terminalde gösterir.

**Varsayılan panel portu: `8790` (tüm kurulumlarda sabittir).**

Tarayıcınızdan şu adres biçimiyle bağlanabilirsiniz:

`http://SUNUCU_IP:8790`

Örnek: `http://192.168.1.111:8790`

**Giriş bilgileri:**
- **Kullanıcı adı:** Sunucudaki normal Linux kullanıcı adınız.
- **Parola:** Kurulum sırasında belirlediğiniz panel parolası.

Sunucunun WiFi IP adresini öğrenmek için:

`ip -4 addr show wlan0`

**Not:** IP adresi her kullanıcıda farklı olabilir. Bilgisayarınız veya telefonunuz sunucuyla aynı yerel ağda olmalıdır.

⚠️ **Güvenlik:** Panel root yetkileriyle çalışır ve şifrelenmemiş HTTP kullanır. Port yönlendirmesi yapmayın veya paneli doğrudan internete açmayın.

| Soru | Anlamı |
| --- | --- |
| Panel için yeni parola | En az 4 karakter; **8+** önerilir |
| TÜM portlar | Ev ağına tüm portları açma seçeneği |
| Sanal klavye | Ekran klavyesi kurulumu |
| overclock | Deneysel hız aşırtma |

> Root yetkili panel için güçlü, benzersiz parola kullanın. Tüm portları açma seçeneğini yalnızca riskleri anlıyorsanız kullanın.

### Panel ve bildirimler

- Ağ veya router değişince panel açılmıyorsa betiği yeniden çalıştırın. IP adresi için `ip -4 addr show wlan0` kullanın.
- Güvenlik duvarını tümüyle kapatmayın; `nft flush` kullanmayın (SSH erişimi kesilebilir).
- ntfy uygulamasında betiğin verdiği rastgele `vince-...` konusuna abone olun. Konuyu gizli tutun.

### Docker

`docker ps` boşsa bu tek başına servisin durduğunu göstermez; çalışan container olmayabilir. Servis durumunu kontrol edin. Gerekirse:

```sh
pkexec sh
rc-update add docker default
rc-service docker start
```

### ⏳ Açılış sonrası bekleme süresi

Kurulum sırasında etkinleştirilen bazı özellikler, telefon açıldıktan yaklaşık **1 dakika sonra** devreye girer:

- **Sanal klavye:** Açılıştan yaklaşık 1 dakika sonra otomatik başlatılır.
- **Overclock (OC):** Etkinleştirildiyse işlemci hızlandırma ayarları yaklaşık 1 dakika sonra uygulanır.

**Not:** Bu gecikmeler normaldir. Sistem yüküne bağlı olarak işlemler biraz daha uzun sürebilir. Her iki özellik de isteğe bağlıdır.

## 4. SIM kart ve Bluetooth

- SIM sonradan takıldıysa: **Panel → Bağlantılar → Mobil veri → SIM'i yeniden tanıt (Re-detect SIM)**. Yaklaşık 1 dakika bekleyip mobil veriyi açın.
- Varsayılan APN: `internet`. Operatörünüz farklıysa panelden değiştirin.
- SIM PIN kilidini önceden kapatın; panelde PIN girişi yoktur.
- Arama ve SMS panelde desteklenmez. Mobil veri yalnızca bir operatör ve eSIM adaptörüyle test edilmiştir.
- Bluetooth tarama, eşleştirme ve bağlanma seçenekleri vardır; gerçek cihazlarla henüz test edilmemiştir. PIN isteyen klavyeler eşleşmeyebilir.

## 5. Güncelleme

Betik kerneli sabitler; bu nedenle `apk upgrade` normalde kerneli güncellemez. Overclock kullanıyorsanız güncellemeden sonra:

```sh
pkexec sh
/usr/local/bin/oc-uygula
reboot
```

## 6. Sorun giderme

- **WiFi yok:** USB üzerinden `ssh KULLANICI@172.16.42.1`.
  
  ### USB üzerinden SSH bağlantısı bekliyorsa

WiFi bağlantısı kesildiğinde USB üzerinden SSH bağlantısı bazen bekleyebilir. Bunun nedeni USB ağ arayüzünün değişmesi, IP adresinin atanmaması veya ağ yönlendirmesi olabilir.

**1. Önce USB bağlantısını kontrol edin (Linux bilgisayarda):**

```sh
ip -br addr
ip route get 172.16.42.1
ping -c 3 -W 2 172.16.42.1
```

USB ağ arayüzü `usb0`, `enx...` veya farklı bir isimle görünebilir.

**2. SSH bağlantısını zaman aşımıyla deneyin:**

```sh
ssh -o ConnectTimeout=5 -o ConnectionAttempts=1 KULLANICI@172.16.42.1
```

Bu komut bağlantı kurulamazsa uzun süre beklemek yerine yaklaşık 5 saniyelik bağlantı zaman aşımı uygular.

**3. Hangi aşamada takıldığını öğrenin:**

```sh
ssh -vvv -o ConnectTimeout=5 KULLANICI@172.16.42.1
```

- `Connection timed out`: IP bağlantısı veya yönlendirme sorunu olabilir.
- `Connection refused`: SSH servisi çalışmıyor olabilir.
- `Permission denied`: Kullanıcı adı veya kimlik doğrulama sorunu olabilir.
- `No route to host`: USB ağ bağlantısı veya yönlendirme sorunu olabilir.

**Not:** USB ağ arayüzü değiştiğinde eski arayüz adına bağlı yapılandırmalar çalışmayabilir. Sorunu doğrulamadan IP adreslerini veya varsayılan ağ geçidini değiştirmeyin.
- **SIM sonradan takıldı:** Panelde **SIM'i yeniden tanıt**.
- **Panel erişilemiyor:** Ağ/router değiştiyse betiği yeniden çalıştırın; `nft flush` kullanmayın.
- **Yapay zekâ desteği:** Bu README'yi paylaşın; loglardan IMEI, ntfy konusu ve token'ları çıkarın.

## Teşekkürler

- Şarj yaması: `hhaa12321`
- Sistem: postmarketOS/Nura ve msm8953-mainline
