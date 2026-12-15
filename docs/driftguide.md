# Driftguide för ExamenAbrete

## Miljö och åtkomst

Kontrollera aktuella IP-adresser före demot om DHCP har delat ut nya adresser. Anpassa de labbspecifika värdena i PowerShell-skripten och HAProxy vid behov.

| System | Adress i labbet | Uppgift |
| --- | --- | --- |
| Windows Server / Hyper-V | `10.6.69.129` | Kör PowerShell-menyn och VM:arna. |
| `exa-zabbix` | `10.6.69.230` | Zabbix, Apache och PostgreSQL. Gränssnittet nås via `/zabbix/`. |
| `exa-ubuntu-base` | Avstängd | Ubuntu-mall för kloning. |
| `exa-linux-01` | `10.6.69.101` | Ordinarie webbserver och mål för feltestet. |
| `exa-linux-02` | `10.6.69.40` | Ordinarie webbserver. |
| `exa-linux-03` | `10.6.69.114` | Påslagen reserv. |
| `exa-linux-04` | `10.6.69.33` | Ansible-kontroller och gemensam webbingång på TCP 8081. |

VM-disken ligger under `C:\VMS`. Kontrollera att bas-VM:n är avstängd, är Generation 2 och har en fristående VHDX. Anslut klonerna till labbets externa switch och se till att DHCP och paketförråden går att nå. Installera Windows ADK Deployment Tools för Oscdimg. VM-skriptet väntar på att Hyper-V ska kunna läsa gästens IPv4-adress via KVP. I Ubuntu behöver KVP-tjänsten verktyg som matchar den körande kärnan.

På Windows-värden används PowerShell 5.1 som administratör. Menyn kan öppna en SSH-tunnel till `exa-zabbix` via `db@10.6.69.230` och använder API:t på `http://127.0.0.1:8080/zabbix/api_jsonrpc.php`. Verifiera Zabbix-serverns SSH-värdnyckel från dess konsol innan tunneln används första gången.

Spara en API-token som har åtkomst till berörda värdar, värdgrupper och mallar. Kör under samma Windows-konto som kommer att använda menyn.

```powershell
Read-Host 'Zabbix API token' -AsSecureString |
    ConvertFrom-SecureString |
    Set-Content -LiteralPath (Join-Path $env:LOCALAPPDATA 'ExamenAbrete-zabbix-token.txt')
```

## Skapa och avveckla en maskin

1. Kör `.\scripts\ExaVmMenu.ps1`. Välj **1 → 1** för Ubuntu. `New-ExaLinuxClone.ps1` hittar ett ledigt namn, kopierar disken och använder modulerna `CloudInit`, `HyperVClone` och `Zabbix`.
2. VM:n får två vCPU och 2 GiB startminne. På seed-ISO:n ligger `meta-data` och `user-data`. Cloud-init ställer in namn och SSH-identitet, installerar `zabbix-agent` och konfigurerar Zabbix-serverns IP för passiv övervakning.
3. När Hyper-V rapporterar en labb-IP skapar skriptet värden i **Linux servers** och kopplar mallen **Linux by Zabbix agent**. Visa meddelandet `SUCCESS` och kontrollera **Monitoring → Latest data → Available memory**.
4. Välj **3** för att avveckla en separat testklon. Kontrollera namn, VM-ID och disk i förhandsvisningen. Bekräfta med `0000`. Zabbix-värden måste vara verifierat inaktiverad innan VM:n tas bort. Värdposten finns sedan kvar som inaktiverad. Ta bort posten manuellt om även historiken ska raderas och namnet ska kunna återanvändas.
5. Kontrollera direkt efteråt att VM och disk är borta. Kontrollera **Monitoring → Problems** för testvärden under och efter avvecklingen. Spara tidsstämplarna till redovisningen. Val **4** används i stället för en VM som fortfarande finns och bara har pausad övervakning. Bekräfta med `YES` efter IP-kontrollen.

På den testade lagringsgrenen kan klonmappen också städas efter att disken tagits bort. Okända filer och referenser från en annan VM eller checkpoint gör att mappen lämnas kvar för granskning. En halvfärdig klon utan värdpost kan behöva städas separat eftersom val 3 kontrollerar att Zabbix-värden finns. Identifiera den via VM-ID och diskväg innan någon fil tas bort.

## Backup och Restore

- **5** exporterar till `C:\ExaBackups\<VM-ID>\<version>`. På `main` sparas två slutförda versioner per VM-ID. På lagringsgrenen sparas den senaste slutförda exporten efter lyckad ny export. Det måste därför finnas utrymme för den nya exporten medan en äldre kopia ligger kvar.
- **6** skapar en kopia med nytt VM-ID och utan nätanslutning. Starta kopian manuellt och kontrollera att Ubuntu går att logga in på.
- **7** kräver en startad, övervakad originalklon och en startad, isolerad kopia från alternativ 6. Originalet behöver ha förväntad VHDX-sökväg och sakna checkpoints. Granska målet innan `0000`. Skriptet pausar övervakningen, flyttar nät och MAC-adress och återanvänder sedan värdposten. Först efter en färsk mätning byter kopian namn och originalet tas bort. Kopian ligger kvar på sin egen Restore-sökväg. Vid ett fel före borttagningen försöker skriptet rulla tillbaka.

## CV Checker med Ansible

Använd Playbook från grenen `feat/cv-checker-ansible`. Kör på den Linux-maskin som kan nå klonerna, i labbet `exa-linux-04`. Ubuntu-målen behöver paketåtkomst, SSH och sudo. Installera kontrollerns paket med `sudo apt update && sudo apt install -y ansible-core sshpass`. Verifiera varje SSH-värdnyckel från respektive Hyper-V-konsol innan du godkänner den vid första anslutningen. Efter återanvändning av en DHCP-adress ska nyckeln verifieras på nytt.

Från projektmappen på kontrollern, kopiera `ansible/inventory.example.ini` till `ansible/inventory.lab.ini`. Fyll i gruppen enligt labbets aktuella adresser:

```ini
[cv_web]
exa-linux-01 ansible_host=10.6.69.101
exa-linux-02 ansible_host=10.6.69.40
exa-linux-03 ansible_host=10.6.69.114

[cv_web:vars]
ansible_user=db
```

Om du verifierade ECDSA-nycklarna som i labbet kan du använda samma val vid första manuella SSH-anslutningen och ange `ansible_ssh_common_args='-o HostKeyAlgorithms=ecdsa-sha2-nistp256'` i inventory vid behov.

```bash
ansible -i ansible/inventory.lab.ini cv_web -m ping --ask-pass
ansible-playbook -i ansible/inventory.lab.ini ansible/cv-checker.yml \
  --ask-pass --ask-become-pass
```

Exemplet använder en gemensam SSH-lösenordsfråga och en sudo-fråga. Vid nyckelbaserad åtkomst kan `--ask-pass` utelämnas. Playbooken bygger samma CV Checker-version på alla tre servrarna och kontrollerar både containern och Nginx. Inspektera **PLAY RECAP** och kontrollera `/health` direkt mot var och en. Den gemensamma ingången från labbnätet är `http://10.6.69.33:8081/`.

## HAProxy på 04

Installera paketet med `sudo apt install -y haproxy`. För den dedikerade labbinstansen användes följande innehåll i `/etc/haproxy/haproxy.cfg`. Spara en kopia av den gamla filen innan du ändrar den.

```haproxy
defaults
    mode http
    timeout connect 3s
    timeout client 30s
    timeout server 30s

frontend cv_checker
    bind *:8081
    use_backend cv_with_standby if { nbsrv(cv_primary) lt 2 }
    default_backend cv_primary

backend cv_primary
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    default-server inter 2s fall 2 rise 2
    server web01 10.6.69.101:80 check
    server web02 10.6.69.40:80 check

backend cv_with_standby
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    default-server inter 2s fall 2 rise 2
    server web01 10.6.69.101:80 check
    server web02 10.6.69.40:80 check
    server web03 10.6.69.114:80 check
```

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg &&
sudo systemctl enable --now haproxy &&
sudo systemctl reload haproxy
```

```mermaid
flowchart TD
    A["Förfrågan till HAProxy"] --> B{"Två friska ordinarie?"}
    B -->|Ja| C["Fördela mellan 01 och 02"]
    B -->|Nej| D["Fördela bland friska 01, 02 och 03"]
```

## Mätvärden, triggers och feltest

- **Item** är värdet Zabbix samlar in. **Trigger** är villkoret som gör ett värde till ett problem. **Action** används för att reagera på en händelse om en sådan regel har konfigurerats. I webbtestet styr HAProxy trafiken genom sina egna hälsokontroller.
- **HTTP:** Under **Data collection → Hosts**, klicka **Web** på raden för `exa-linux-01`. Skapa `CV Checker HTTP` med intervallet `15s`. Lägg till steget `Health` mot `http://10.6.69.101/health` med förväntad status `200`. Lägg till en Warning-trigger under **Triggers** på samma värd:

```text
last(/exa-linux-01/web.test.fail[CV Checker HTTP])>0
```

Värdet `0` betyder att inget steg misslyckades. När kontrollen åter lyckas går triggern tillbaka. Kontrollera **Monitoring → Latest data** och **Monitoring → Problems**. Vill du övervaka den gemensamma adressen också kan du lägga en separat Web scenario på 04 mot `http://10.6.69.33:8081/health`.

- **Disk:** På `exa-hyperv-host` användes två passiva agent-items för C:, `vfs.fs.size[C:,free]` i byte och `vfs.fs.size[C:,pused]` i procent. Labbets Warning-tröskel var under 200 GiB ledigt eller över 60 % använt.

```text
last(/exa-hyperv-host/vfs.fs.size[C:,free])<214748364800 or last(/exa-hyperv-host/vfs.fs.size[C:,pused])>60
```

- **Omstart och agentstatus:** Linux-mallen kan visa att en VM nyligen startat eller att agenten varit otillgänglig. Filtrera Problems till HTTP-triggern när du vill visa webbtestet. Omstartshändelsen från 03 berodde på en tidigare uppstart.

### Spela in fel och återhämtning

1. Låt alla tre webb-VM:ar vara påslagna. Kontrollera att Zabbix HTTP-steget för 01 har värdet 0.
2. Spara blocket nedan som `test-cv-failover.sh` på **04**, kör `bash ./test-cv-failover.sh` och låt det gå medan du gör testet.
3. Öppna en separat konsol till **01**, kontrollera `hostname` och kör `sudo systemctl stop nginx`. Fånga varningen i Problems och de första svaren från 03 i CSV.
4. På **01**, kör `sudo systemctl start nginx`. Vänta på Resolved och på att nya anrop åter går till 01 och 02. Låt 03 förbli påslagen så att loggen visar att HAProxy slutat använda den. Avsluta loggningen med Ctrl+C.

```bash
#!/usr/bin/env bash
set -u

url="${1:-http://127.0.0.1:8081/health}"
log="cv-failover-$(date +%Y%m%d-%H%M%S).csv"
printf 'timestamp,http_status,backend\n' | tee "$log"

while true; do
    timestamp=$(date -Iseconds)
    if headers=$(curl -sS --max-time 3 -D - -o /dev/null "$url" 2>/dev/null); then
        status=$(awk '/^HTTP\// {code=$2} END {print code}' <<< "$headers")
        backend=$(awk 'tolower($1)=="x-backend:" {
            sub(/\r$/, "", $2)
            print $2
            exit
        }' <<< "$headers")
    else
        status=000
        backend=
    fi
    printf '%s,%s,%s\n' "$timestamp" "$status" "${backend:-none}" | tee -a "$log"
    sleep 1
done
```

`000` betyder att skriptet saknade ett HTTP-svar för den förfrågan. `200` tillsammans med `exa-linux-03` visar att reserven faktiskt tog emot trafik.

### Referenser

- [Zabbix 7.0 – mätvärden för webbövervakning](https://www.zabbix.com/documentation/7.0/en/manual/web_monitoring/items)
- [HAProxy 2.8 – konfigurationsmanual](https://docs.haproxy.org/2.8/configuration.html)
- [CV Checker – källkod och tidigare CI/CD-arbete](https://github.com/MohammadRezaHeydari-se/cv-checker-cicd)
