# Agenda do Mestrado

Aplicativo de gestão de tempo para organizar os prazos de um mestrado em Física: artigos, leituras, listas de exercícios, montagens de experimento e outras tarefas.

Funciona de dois jeitos: como página no navegador ou como app nativo para macOS.

## Funcionalidades

- **Tipos de tarefa:** artigo, leitura, lista de exercícios, montagem de experimento e outro, cada um com sua cor.
- **Campos:** disciplina, prazo, horário opcional, prioridade, horas estimadas, notas e etapas (por exemplo, cada questão de uma lista). O progresso é calculado a partir das etapas.
- **Painel por urgência:** atrasadas, hoje, próximos 7 dias, próximas semanas e mais adiante.
- **Resumo no topo:** tarefas atrasadas, que vencem hoje, dos próximos 7 dias e horas de trabalho restantes na semana.
- **Calendário mensal:** clique num dia para criar uma tarefa com aquele prazo.
- **Disciplinas:** adicionar, renomear (as tarefas acompanham o novo nome) e remover (as tarefas são mantidas, sem disciplina).
- **Filtros e busca** por tipo, disciplina e texto.
- **Backup** em JSON (exportar e importar).
- **Tema claro e escuro**, conforme o sistema.

### Só no app para macOS

- **Dados em arquivo:** `~/Library/Application Support/Agenda do Mestrado/agenda.json`, com backup diário (mantém os últimos 30).
- **Lembretes do sistema:** na véspera às 9h e no dia às 8h. Com horário definido, também 2 horas antes. Artigos, montagens de experimento e tarefas de 8 horas ou mais avisam também 3 dias antes.
- **Número no ícone do Dock** com as tarefas atrasadas ou que vencem hoje.
- **Menus e atalhos:** ⌘N nova tarefa, ⌘⇧D disciplinas, ⌘1/⌘2/⌘3 Painel/Calendário/Concluídas, ⌘F buscar, ⌘⇧E/⌘⇧I exportar/importar backup.

## Usar no navegador

Abra o `index.html` direto no navegador ou sirva a pasta localmente:

```bash
python3 -m http.server 8765
```

e acesse <http://localhost:8765>. No navegador os dados ficam no `localStorage`.

## Compilar o app para macOS

Requer macOS 13 ou mais recente e o Xcode (ou as Command Line Tools) instalado.

```bash
./macos/build.sh
```

O app é gerado em `build/Agenda do Mestrado.app`, com assinatura ad-hoc. Para instalar:

```bash
ditto "build/Agenda do Mestrado.app" "/Applications/Agenda do Mestrado.app"
```

## Estrutura

| Arquivo | Conteúdo |
| --- | --- |
| `index.html` | Interface completa (HTML, CSS e JavaScript, sem dependências) |
| `macos/main.swift` | App nativo: janela com WebKit, armazenamento, lembretes, selo do Dock e menus |
| `macos/make_icon.swift` | Gera o ícone do app |
| `macos/Info.plist` | Metadados do pacote `.app` |
| `macos/build.sh` | Compila, gera o ícone, monta e assina o `.app` |
