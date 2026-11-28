# Postilla

Histórias em italiano com dicionário monolíngue, offline. App Flutter (iOS e Android). O que entra em cada versão está em [docs/roadmap.md](docs/roadmap.md); specs em [docs/](docs/) (mapa em [AGENTS.md](AGENTS.md#docs)); termos em [GLOSSARY.md](GLOSSARY.md).

## Conteúdo

Cada flavor traz um seed fixado no `content.lock` (ARQ-14): o `prod`, de produção; o `dev`, do staging. O seed tem o dicionário, cada história publicada em `it` e `pt-BR` com a narração, as listas e o cursor do feed; na primeira abertura o app o aplica e a sincronização segue dali. O dicionário vem do `postilla-content` pelo bucket (`dict/latest`); as histórias, do `postilla-backend`.

```
make seed     # fixa os dois seeds a partir dos ambientes no ar (content.lock, seed/<flavor>/)
make fetch    # baixa e confere o que o content.lock fixa, em assets/seed/
```

`make seed` só quando o conteúdo publicado muda; o `content.lock` e o `seed/` vão para o git, o `assets/seed/` não. Os testes leem o seed de produção e, para os casos que o catálogo real não tem, o catálogo inventado em `test/fixtures/index_fixture.json` (`dart run tool/make_index_fixture.dart`).

## Rodar e testar

```
flutter run
dart analyze
flutter test
```

Os testes usam o seed de produção de `assets/seed/prod/` (ARQ-93): rode o `make fetch` antes. Os testes de integração (`test/`, `flutter test`) rodam no computador; os testes de dispositivo (`integration_test/`, `make test-device DEVICE=<id>`) rodam o app inteiro num simulador ou aparelho, com os canais nativos reais (ARQ-92).
