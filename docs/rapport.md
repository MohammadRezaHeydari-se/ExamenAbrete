# ExamenAbrete – rapportutkast

Mohammad Reza Heydari · DevOps Engineer (DEVOPS25), Nackademin · Status 7 december 2026

## Syfte och avgränsning

Arbetet undersöker hur en virtuell Linuxmaskin kan skapas i Hyper-V, anslutas till Zabbix och avvecklas med automatiserade kommandon. Första etappen omfattar en testmaskin åt gången. Zabbix-servern är den fasta övervakningsplattformen. Vid planerad avveckling ska testmaskinen tas bort från övervakningen före borttagningen i Hyper-V för att undvika falska larm.

## Genomförande hittills

VirtualBox användes i den ursprungliga planeringen. Den genomförda installationen använder den tillgängliga Windows Server 2022-värden med Hyper-V. Zabbix installerades i en separat virtuell maskin, `exa-zabbix`, med Ubuntu Server 24.04.5 LTS (amd64). PostgreSQL 16 och Apache installerades i samma VM tillsammans med Zabbix Server, webbgränssnittet och agenten.

Inledningsvis saknade nätverksgränssnittet en IPv4-adress och en standardrutt. Syntaxen och indragen i Netplan-konfigurationen korrigerades, och den virtuella maskinen fick en statisk IPv4-adress. Därefter verifierades kontakten med standardgatewayen, namnuppslagningen och åtkomsten till Ubuntus paketarkiv. SSH-anslutningen från Windows-värden fungerade också.

Zabbix paketkälla lades till från projektets officiella paketarkiv. Det första paketinstallationsförsöket hittade inte Zabbix-paketen. Efter att APT:s paketlistor uppdaterats gick installationen igenom. Därefter skapades databasen och webbinstallationen slutfördes.

## Verifierat resultat

| Kontroll | Observerat resultat |
| --- | --- |
| Nätverk | Standardgatewayen svarade på tre av tre ping. Ubuntu kunde hämta och installera paket. |
| Administration | SSH-inloggning från Windows Server till Ubuntu fungerade. |
| Zabbix Server | Instrumentpanelen visade `Zabbix server is running: Yes`. |
| Versioner | Server och webbgränssnitt visade båda 7.0.32. |
| Mätdata | Instrumentpanelen visade CPU-utnyttjande för Zabbix egen VM. |

### Övervakning av en separat Linux-VM

Testmaskinen `exa-linux-01` skapades manuellt i Hyper-V. Zabbix-agenten konfigurerades för passiva kontroller, vilket innebär att Zabbix-servern hämtar mätvärden från agenten. I **Monitoring → Latest data** visades `Available memory` på **1,53 GB**. Mätvärdet hade hämtats **9 sekunder** före skärmbilden. Totalt visade vyn **73 övervakningsobjekt med data**.

### Automatiserad kloning och VM-meny

Ubuntu-kloner skapades med PowerShell, Hyper-V och cloud-init. Klon nummer 07 anslöts till Zabbix utan att operatören behövde ange API-tokenen under körningen. Klon nummer 08 startade från den uppdelade versionen och fick en IPv4-adress via DHCP.

En PowerShell-meny har lagts till för skapande, inventering och avveckling. Inventeringen hämtar nätverk och VHDX-storlek från Hyper-V samt tillgängliga gästvärden från Zabbix. Vid avveckling väljer operatören en VM efter listnummer. Verktyget binder valet till VM-ID, visar målet och kräver koden 0000. Det verifierar därefter att övervakningen är inaktiverad innan VM:n och dess disk tas bort. Värdposten sparas i inaktiverat skick.

## Återstående verifiering

På labbvärden ska menyn provas med en befintlig testklon. Kontrollera nät och volymvärden, avbryt en borttagning med fel kod och verifiera därefter en bekräftad avveckling. Kontrollera den inaktiverade värdposten, att VM och VHDX har försvunnit samt om Zabbix registrerade något nytt falskt larm. Testa också timeout, avbrott och en upprepad avveckling.

## Test av säkerhetskopiering och återställning

Den 8 december 2026 verifierades en manuell återställning av exporten från `exa-linux-10`. Kopian fick namnet `exa-restore-10` och ett nytt Hyper-V-ID. Båda VM:arna kördes samtidigt och kopian saknade en ansluten virtuell switch. Ubuntu startade, inloggningen fungerade och rotfilsystemet var tillgängligt.

Menyn har fått funktioner för manuell export med två sparade versioner per VM och för isolerad återställning. Menyflödet, automatisk gallring och hantering av misslyckad export återstår att testa på Hyper-V-värden. Ett senare steg är att verifiera byte till en återställd VM och ny insamling i Zabbix.

### Byte till en återställd VM

I det manuella nätverkstestet fick den återställda maskinen först bara loopback som IPv4-adress. Netplan matchade originalets MAC-adress. När originalet kopplades från och MAC-adressen flyttades till kopian fick kopian en DHCP-adress. För att Hyper-V skulle kunna läsa adressen behövde KVP-tjänsten dessutom verktygspaketet för den körande Ubuntu-kärnan.

Menyflödet för byte kräver en isolerad och kontrollerad kopia. Efter operatörens bekräftelse valideras en ny mätning i Zabbix innan kopian tar över namnet och originalet tas bort. Samma Zabbix-värd används för att behålla dess historik. Det automatiserade flödet ska verifieras i labbet med både lyckat byte och utebliven IP eller mätning.
