# ExamenAbrete

Examensarbete inom DevOps Engineer (DEVOPS25) vid Nackademin.

## Syfte

Projektet undersöker hur virtuella Linuxmaskiner kan skapas, övervakas och avvecklas automatiskt med Hyper-V och Zabbix.

## Labbmiljö och status

Labbmiljön körs på Windows Server 2022 med Hyper-V i en labbmiljö. Zabbix Server och webbgränssnittet kör version 7.0.32 på Ubuntu Server 24.04.5 LTS i den virtuella maskinen `exa-zabbix`, tillsammans med PostgreSQL och Apache.

Grundinstallationen är verifierad. Zabbix visar att servern körs och tar emot CPU-mätdata från sin egen Linux-VM. Zabbix tar nu emot mätdata från den separata Linux-VM:n `exa-linux-01`. Nästa steg är att förbereda en basavbildning och verifiera att en klon får en egen identitet.

## Planerat arbetsflöde

1. Ett kommando skapar och startar en Linux-VM, väntar tills den är redo, installerar och konfigurerar Zabbix-agenten och verifierar att Zabbix tar emot färska mätdata.
2. Ett separat kommando tar bort maskinen från övervakningen och raderar den därefter i Hyper-V. Testet ska visa att planerad avveckling inte orsakar falska larm.

Se [rapportutkastet](docs/rapport.md) och [projektchecklistan](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/issues/2).
