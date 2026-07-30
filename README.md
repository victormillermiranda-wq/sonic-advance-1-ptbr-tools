# Sonic Advance 1 PT-BR — Ferramentas

Controlador autocorretivo e autoatualizável para compilação, diagnóstico e localização de **Sonic Advance 1** em português brasileiro.

**Repositório oficial:** `victormillermiranda-wq/sonic-advance-1-ptbr-tools`

## Crédito do projeto

`TRADUÇÃO: VICTOR MILLER - PLANETA SONIC`

## O que esta primeira versão faz

- mantém um único BAT permanente;
- consulta `manifest.json` no GitHub;
- baixa e verifica o motor por SHA-256;
- mantém `current.txt` e `last_good.txt`;
- retorna automaticamente à última versão funcional;
- valida WSL, estrutura do projeto e espaço livre;
- copia a decompilação para um workspace Linux sem espaços nem acentos;
- reaproveita ou reconstrói o `agbcc`;
- tenta múltiplas estratégias de compilação;
- compila apenas Sonic Advance 1;
- valida tamanho, cabeçalho GBA, código `ASOP`, SHA-1 e SHA-256;
- abre somente um TXT final;
- preserva a base original.

## Instalação no computador do projeto

1. Publique estes arquivos no GitHub pelo GitHub Desktop.
2. Copie somente `bootstrap\SONIC_ADVANCE_1_CONTROLADOR.bat`.
3. Cole o BAT na raiz da decompilação, ao lado de `Makefile` e `config.mk`.
4. Dê duplo clique.

O motor será instalado em:

`%LOCALAPPDATA%\PlanetaSonicTools\sonic-advance-1`

Os resultados serão gravados em:

`TRABALHO\SONIC_ADVANCE_1_CONTROLADOR`

## BATs antigos

Os BATs V1, V2, V3, V4, V4.1 e V4.2 não devem ser publicados neste repositório. Eles permanecem apenas como arquivo histórico local. As funções úteis foram consolidadas em módulos separados.

## Arquivos proibidos

Não publique ROMs, builds `.gba`, arquivos comerciais, saves, tokens, pastas `TRABALHO`, caches ou backups.
