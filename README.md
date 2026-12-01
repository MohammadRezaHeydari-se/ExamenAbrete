# ExamenAbrete

Examensarbete inom DevOps Engineer (DEVOPS25) vid Nackademin.

## Syfte

Projektet undersöker hur virtuella maskiner kan skapas, övervakas och
avvecklas automatiskt med VirtualBox och Zabbix.

## Planerat arbetsflöde

1. Ett kommando skapar och startar en virtuell Linuxmaskin, väntar tills
   maskinen är redo, installerar och konfigurerar Zabbix-agenten och
   verifierar att Zabbix tar emot mätdata.

2. Ett separat kommando tar bort maskinen från övervakningen och raderar
   den därefter i VirtualBox. En planerad avveckling ska inte orsaka
   falska larm.

## Omfattning och status

Linux är första etappen. Den föreslagna labbmiljön använder en separat
virtuell maskin för Zabbix Server och en testmaskin åt gången.

Projektet är i planeringsfasen. Körinstruktioner läggs till när respektive
steg har verifierats. Projektets checklista finns i [GitHub Issue #2](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/issues/2).
