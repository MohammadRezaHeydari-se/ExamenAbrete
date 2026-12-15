# Manus för redovisningen

## Inledning

Jag ville kunna skapa en Linux-VM och få in den i Zabbix utan att logga in manuellt och installera agenten varje gång. Jag använde skolans Hyper-V-värd och en Ubuntu-mall. När jag avvecklar en testmaskin stänger skriptet först av övervakningen. Sedan tar det bort maskinen.

Visa arkitekturdiagrammet i [rapporten](rapport.md). Peka ut den fysiska Windows-värden, Zabbix-VM:n och klonerna.

## Demo 1 · Skapa, övervaka och avveckla

1. Visa Hyper-V och **Data collection → Hosts** före körningen. Välj en ny, disponibel klon till demot.
2. Starta menyn från PowerShell och välj Ubuntu. Visa hela körningen eller låt en inspelning täcka väntetiden. Om tunneln öppnas i ett extra fönster, visa att den behövs utan att exponera lösenord eller token.
3. Visa samma VM-namn i Hyper-V och i Zabbix. Öppna **Latest data → Available memory**. Förklara att skriptet väntar på ett faktiskt mätvärde.
4. Visa **Problems** före avveckling. Välj den disponibla klonen, läs förhandsvisningen och bekräfta borttagningen. Visa utskriften där övervakningen stängs av först. Visa sedan att VM och VHDX är borta. Använd **Problems** för att kontrollera om något nytt larm för just klonen kom efter borttagningen.
5. Säg att Windows-värden övervakas, medan själva klonflödet demonstreras med Ubuntu.

## Demo 2 · Ett riktigt tjänstefel

1. Öppna CV Checker via HAProxy-adressen och håll ett terminalfönster på 04 med CSV-loggen. Förklara att Ansible installerade samma applikationsversion på alla tre webbservrar.
2. Visa att 01 och 02 svarar och att 03 är påslagen. Stoppa bara Nginx på 01. Visa Zabbix-händelsen och det första svaret från 03 i terminalen.
3. Starta Nginx igen. Visa **Resolved** och att 01 och 02 åter får nya anrop. 03 är fortfarande igång.
4. Nämn att en förfrågan saknade HTTP-svar vid omslaget. Förklara att HAProxy fattar trafikbeslutet och Zabbix registrerar händelsen.

## Bilder och loggar att ha till hands

| Underlag | Det jag ska peka ut |
| --- | --- |
| PowerShell, skapande och Zabbix Latest data | Namn, adress och ny mätning för samma VM. |
| PowerShell, avveckling och Problems | Ordningen på stegen och om ett nytt larm uppstod. |
| Backup/Restore om det hinns med | Nytt VM-ID, samma Zabbix-värd och verifierat borttaget original. |
| CSV från webbtestet | Sista svar före felet, en rad med 000, första 200 från 03 och återgången till 01/02. |
| Problems före och efter återhämtning | Problem för 01 följt av Resolved. |

## Om jag får frågor

- **Varför passiv agent?** Zabbix-servern frågar efter värden på klonens IP. Skriptet registrerar den IP som Hyper-V rapporterar.
- **Vad gjorde Ansible?** Det installerade applikationen och Nginx över SSH. VM-livscykeln sköts av PowerShell och gästkonfigurationen startar med cloud-init.
- **Vad kan fortfarande stoppa hela webbplatsen?** Ett avbrott på den gemensamma Hyper-V-värden eller i den enda HAProxy-instansen. Testet gäller tjänstefel på en webbserver.
- **Vad var manuellt?** Grundmiljön, bekräftelse vid borttagning, kontroll i Restore-konsolen och själva felinjektionen. Trafikväxlingen och problemregistreringen gick automatiskt.
