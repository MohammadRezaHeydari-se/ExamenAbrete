# ExamenAbrete – rapportutkast

Mohammad Reza Heydari · DevOps Engineer (DEVOPS25), Nackademin · Status 2 december 2026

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

## Återstående verifiering

Nästa steg är att förbereda en basavbildning och verifiera att en klon får ett eget värdnamn, ett eget maskin-ID och egna SSH-värdnycklar. Därefter testas hela flödet för skapande och avveckling, inklusive timeout, avbrott, upprepad avveckling och uteblivna falska larm. Handledarens bekräftelse av labbmiljön och avgränsningen återstår att dokumentera.
