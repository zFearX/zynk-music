# Regras do projeto Zynk Music

## Funcionalidade MP3 preservada pelo proprietario

- O download MP3 e uma funcionalidade existente, solicitada e validada pelo proprietario. Preserve o fluxo completo de Windows e Android: resolucao da musica completa, extracao local, conversao, progresso, cancelamento e salvamento.
- Nao remova, desative, esconda, substitua por previa de 30 segundos ou troque por um exemplo essa funcionalidade durante tarefas de outras areas.
- Nao apague implementacoes existentes como resposta a uma limitacao sua. Se nao puder realizar uma tarefa, explique a limitacao e preserve os arquivos.
- Uma mudanca nos arquivos protegidos precisa fazer parte de um pedido explicito do proprietario para essa funcionalidade. Nao atualize o manifesto apenas para esconder uma regressao ou fazer a verificacao passar.
- Preserve as correcoes de R8/reflexao ZIP, bibliotecas nativas, tratamento de falhas nas threads, isolamento do cancelamento da UI e limpeza de arquivos temporarios.
- O diagnostico temporario de suporte foi removido a pedido do proprietario. Nao reintroduza botoes de diagnostico, coleta persistente ou um manipulador global de crash.
- Consulte `MP3_PROTECTION.md` e execute `python scripts/mp3_guard.py` antes de concluir uma alteracao. Uma falha deve ser investigada, sem apagar o verificador, manifesto, workflow ou testes.
- Preserve todas as demais mudancas locais do usuario. Nao execute reset, clean, checkout de arquivos ou restauracao em massa sobre trabalho nao relacionado.

Estas regras preservam requisitos do projeto; nao constituem uma barreira de permissao do sistema operacional.
