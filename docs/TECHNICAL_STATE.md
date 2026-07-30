# Estado técnico consolidado

## Causas raiz comprovadas

1. O argumento `/LOG:` do Robocopy foi montado sem o caminho.
2. O `install.sh` do agbcc não coloca aspas nas referências ao destino.
3. A função PowerShell anterior escreveu mensagens no pipeline e misturou stdout com o código de retorno.
4. PowerShell e Bash grandes embutidos num BAT único multiplicaram os pontos de falha.
5. As tentativas anteriores descobriram apenas um erro por execução, sem pré-flight consolidado.

## Soluções incorporadas

- bootstrap pequeno;
- motor PowerShell externo;
- execução de processos com objeto estruturado;
- scripts WSL enviados por stdin, sem caminho temporário a converter;
- workspace Linux nativo;
- instalação manual e corretamente quotada do agbcc;
- validação por artefato real;
- múltiplas estratégias internas;
- checkpoints;
- um único relatório final.
