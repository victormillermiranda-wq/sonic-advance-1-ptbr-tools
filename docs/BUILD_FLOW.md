# Fluxo de compilação

1. O bootstrap cria o TXT de emergência.
2. Consulta o manifest remoto.
3. Verifica SHA-256 do motor.
4. Instala em uma pasta versionada.
5. Executa pré-flight.
6. Copia a fonte para o sistema de arquivos Linux.
7. Reutiliza, repara ou recompila o agbcc.
8. Executa estratégias de build de SA1.
9. Copia a ROM para o Windows.
10. Valida cabeçalho e hashes.
11. Promove a versão do motor a `last_good`.
12. Abre um único relatório e o resultado.
