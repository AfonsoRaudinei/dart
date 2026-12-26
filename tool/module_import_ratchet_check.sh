#!/usr/bin/env bash
# =============================================================================
# REGRA-MODULE-IMPORT-1 — nenhum import novo entre módulos (ratchet)
#
# Todo import/export em lib/modules/A/ que aponte para lib/modules/B/ (A != B),
# por package:soloforte_app/ ou caminho relativo, precisa estar em
# tool/module_import_legacy_allowlist.txt. A lista só pode diminuir: entrada
# que não existe mais no código também falha.
#
# Ignora *.g.dart e *.freezed.dart.
#
# Uso:
#   tool/module_import_ratchet_check.sh           # valida (exit 1 se violar)
#   tool/module_import_ratchet_check.sh --gerar   # imprime as entradas atuais
# =============================================================================
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

exec perl - "${1:-}" <<'PERL'
use strict;
use warnings;
use File::Find;

my $mode = shift // '';
my $allow_file = 'tool/module_import_legacy_allowlist.txt';

sub resolve {
  my ($from, $uri) = @_;
  my $path;
  if ($uri =~ m{^package:soloforte_app/(.*)$}) {
    $path = "lib/$1";
  } elsif ($uri =~ /^[a-z]+:/) {
    return;
  } else {
    (my $dir = $from) =~ s{/[^/]*$}{};
    $path = "$dir/$uri";
  }
  my @parts;
  for my $seg (split m{/+}, $path) {
    next if $seg eq '.';
    if ($seg eq '..') { pop @parts; next; }
    push @parts, $seg;
  }
  return join '/', @parts;
}

# Argumento de metadata: strings com escape, um nível de (), demais chars.
my $meta_arg = qr{
  (?:
      '(?:\\.|[^'\\\n])*'
    | "(?:\\.|[^"\\\n])*"
    | \(
        (?:
            '(?:\\.|[^'\\\n])*'
          | "(?:\\.|[^"\\\n])*"
          | [^()'"]
        )*
      \)
    | [^()'"]
  )*
}x;

my %found;
find({ no_chdir => 1, wanted => sub {
  my $path = $File::Find::name;
  return unless -f $path && $path =~ /\.dart$/ && $path !~ /\.(?:g|freezed)\.dart$/;
  my ($module) = $path =~ m{^lib/modules/([^/]+)/} or return;

  open my $fh, '<', $path or die "não abriu $path: $!";
  local $/;
  my $src = <$fh> // '';
  close $fh;

  # Remove comentários sem confundir "//" dentro de string.
  $src =~ s{('''.*?'''|""".*?"""|'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*")|//[^\n]*|/\*.*?\*/}{$1 // ' '}ges;

  # A diretiva vai até o ";" (pode quebrar linha e ter import condicional).
  # Metadata Dart (@Deprecated('x'), @pragma(...), …) pode preceder import/export.
  # No argumento, ")" vale dentro de string (aspas simples/duplas, com escape)
  # e em um nível de parênteses aninhados — senão @Deprecated('use foo()') some.
  while ($src =~ /(?:^|(?<=;))[ \t]*(?:@\w[\w.]*(?:\s*\($meta_arg\))?\s*)*(?:import|export)\s*(['"][^;]*);/mg) {
    my $body = $1;
    while ($body =~ /(['"])(.*?)\1/g) {
      my $target = resolve($path, $2) // next;
      my ($other) = $target =~ m{^lib/modules/([^/]+)/} or next;
      $found{"$path -> $target"} = 1 if $other ne $module;
    }
  }
}}, 'lib/modules') if -d 'lib/modules';

if ($mode eq '--gerar') {
  print "$_\n" for sort keys %found;
  exit 0;
}

open my $fh, '<', $allow_file or do { print "   $allow_file ausente\n"; exit 1; };
my %allow;
my $failed = 0;
while (my $line = <$fh>) {
  next if $line =~ /^\s*(#|$)/;
  my ($from, $to) = $line =~ /^(\S+) -> (\S+)\s*$/
    or do { print "   linha inválida em $allow_file: $line"; $failed = 1; next; };
  $allow{"$from -> $to"} = 1;
}
close $fh;

for my $entry (sort keys %found) {
  next if $allow{$entry};
  $failed = 1;
  print "   → import novo entre módulos: $entry\n";
}

for my $entry (sort keys %allow) {
  next if $found{$entry};
  $failed = 1;
  print "   → entrada obsoleta, apague de $allow_file: $entry\n";
}

exit $failed;
PERL
