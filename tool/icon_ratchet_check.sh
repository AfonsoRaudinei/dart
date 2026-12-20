#!/usr/bin/env bash
# =============================================================================
# REGRA-ICON-1 — nenhum ícone novo em sheets, cards e botões (ratchet)
#
# Conta Icons.* / CupertinoIcons.* / SFIcons.* por arquivo e compara com
# tool/icon_legacy_allowlist.txt. A contagem só pode diminuir.
#
# Alcance: arquivos de lib/ com sheet, card, button, botao ou botoes no nome,
# mais os que usam SoloForteSheetVisuals, SheetAction* ou showSoloForteSheet.
#
# Ícone que é a própria ação (não enfeite) pode entrar com o motivo na mesma
# linha ou na linha de cima:   // icone-acao: abre a câmera
#
# Uso:
#   tool/icon_ratchet_check.sh           # valida (exit 1 se houver ícone novo)
#   tool/icon_ratchet_check.sh --gerar   # imprime a contagem atual
# =============================================================================
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

exec perl - "${1:-}" <<'PERL'
use strict;
use warnings;
use File::Find;

my $mode = shift // '';
my $allow_file = 'tool/icon_legacy_allowlist.txt';

my (%count, %lines);
find({ no_chdir => 1, wanted => sub {
  my $path = $File::Find::name;
  return unless -f $path && $path =~ /\.dart$/ && $path !~ /\.g\.dart$/;

  open my $fh, '<', $path or die "não abriu $path: $!";
  my @src = <$fh>;
  close $fh;

  my $in_scope = $path =~ m{(?:sheet|card|button|botao|botoes)[^/]*\.dart$}
    || grep { /SoloForteSheetVisuals|SheetAction(?:Button|Row|Group)|showSoloForteSheet/ } @src;
  return unless $in_scope;

  my $marked_above = 0;
  for my $i (0 .. $#src) {
    my $line = $src[$i];
    my $marked = $line =~ m{//\s*icone-acao:\s*\S};
    if ($line =~ m{^\s*//}) { $marked_above ||= $marked; next; }
    my @hits = $line =~ /\b(?:CupertinoIcons|SFIcons|Icons)\.\w+/g;
    if (@hits && !$marked && !$marked_above) {
      $count{$path} += @hits;
      push @{ $lines{$path} }, ($i + 1) . ": " . join(', ', @hits);
    }
    $marked_above = 0;
  }
}}, 'lib');

if ($mode eq '--gerar') {
  print "$_ $count{$_}\n" for sort keys %count;
  exit 0;
}

open my $fh, '<', $allow_file or do { print "   $allow_file ausente\n"; exit 1; };
my %allow;
while (<$fh>) {
  next if /^\s*(#|$)/;
  my ($path, $n) = /^(\S+)\s+(\d+)\s*$/ or do { print "   linha inválida em $allow_file: $_"; exit 1; };
  $allow{$path} = $n;
}
close $fh;

my $failed = 0;
for my $path (sort keys %count) {
  my $limit = $allow{$path} // 0;
  next if $count{$path} <= $limit;
  $failed = 1;
  print "   → $path: $count{$path} ícone(s), limite $limit\n";
  print "       linha $_\n" for @{ $lines{$path} };
}

for my $path (sort keys %allow) {
  my $now = $count{$path} // 0;
  print "   AVISO $path: caiu de $allow{$path} para $now — atualize $allow_file\n"
    if $now < $allow{$path};
}

exit $failed;
PERL
