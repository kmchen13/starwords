#!/usr/bin/perl
# bin/replace_debug_prints.pl --dry-run    # simulation
# bin/replace_debug_prints.pl              # exécution réelle
use strict;
use warnings;
use File::Find;
use File::Copy qw(copy);
use FindBin qw($Bin);

my $ROOT = "$Bin/..";
my $LIB  = "$ROOT/lib";
my $CALL = q{AppLog().log('DEBUG', };

my $dry = 0;
for (@ARGV) {
    if ($_ eq '--dry-run' || $_ eq '-n') { $dry = 1 }
    else { die "Usage: $0 [--dry-run]\n" }
}
die "Dossier lib/ introuvable : $LIB\n" unless -d $LIB;

# Nom du paquet lu dans pubspec.yaml
open my $ph, '<', "$ROOT/pubspec.yaml" or die "pubspec.yaml illisible : $!\n";
my ($pkg) = map { /^name:\s*(\w+)/ ? $1 : () } <$ph>;
close $ph;
die "Nom du paquet introuvable\n" unless $pkg;
my $IMPORT = "import 'package:$pkg/services/app_log.dart';";

# Position qui suit la chaîne Dart commençant en $i (gère ${...} imbriqués)
sub string_end {
    my ($s, $i, $raw) = @_;
    my $q = substr($$s, $i, 3);
    $q = substr($$s, $i, 1) unless $q eq "'''" || $q eq '"""';
    $i += length $q;
    while ($i < length $$s) {
        return $i + length $q if substr($$s, $i, length $q) eq $q;
        if (!$raw && substr($$s, $i, 1) eq '\\') { $i += 2; next }
        if (!$raw && substr($$s, $i, 2) eq '${') {
            my $depth = 1;
            $i += 2;
            while ($i < length($$s) && $depth) {
                my $c = substr($$s, $i, 1);
                if ($c eq "'" || $c eq '"') {
                    $i = string_end($s, $i, substr($$s, $i - 1, 1) eq 'r');
                    next;
                }
                $depth++ if $c eq '{';
                $depth-- if $c eq '}';
                $i++;
            }
            next;
        }
        $i++;
    }
    return $i;
}

# Copie du source où chaînes et commentaires sont remplacés par des espaces
sub mask {
    my ($src) = @_;
    my $m = $src;
    my $i = 0;
    while ($i < length $src) {
        pos($src) = $i;
        my $end;
        if    ($src =~ m{\G//[^\n]*}gc)  { $end = pos($src) }
        elsif ($src =~ m{\G/\*.*?\*/}gcs){ $end = pos($src) }
        elsif ($src =~ m{\G(?=['"])}gc) {
            $end = string_end(\$src, $i, $i && substr($src, $i - 1, 1) eq 'r');
        }
        else { $i++; next }
        $end = length $src if $end > length $src;
        (my $blank = substr($src, $i, $end - $i)) =~ s/[^\n]/ /g;
        substr($m, $i, $end - $i) = $blank;
        $i = $end;
    }
    return $m;
}

sub line_of { my ($s, $p) = @_; return 1 + (substr($s, 0, $p) =~ tr/\n//) }

my ($total, @manual) = (0);

sub process_file {
    my ($file) = @_;
    return unless -f $file && $file =~ /\.dart$/;
    return if $file =~ m{/app_log\.dart$};     # évite la récursion
    (my $rel = $file) =~ s{^\Q$ROOT\E/}{};

    open my $fh, '<', $file or do { warn "Lecture impossible : $rel ($!)\n"; return };
    local $/;
    my $src = <$fh>;
    close $fh;

    my $m = mask($src);
    my @edits;    # [début, longueur, nouveau texte]

    while ($m =~ /(?<![\w.\$])(?:debugPrint|print|AppLog\(\)\.log)\s*\(/g) {
        my ($start, $arg) = ($-[0], $+[0]);
        my $done = substr($m, $start, 6) eq 'AppLog';
        next if $done && substr($src, $arg) !~ /\A\s*['"]DEBUG['"]/;
        my ($i, $depth) = ($arg, 1);
        while ($i < length($m) && $depth) {
            my $c = substr($m, $i++, 1);
            $depth++ if $c eq '(';
            $depth-- if $c eq ')';
        }
        if ($depth) { warn "$rel:" . line_of($src, $start) . " parenthèse non fermée\n"; next }

        my $before = substr($m, 0, $start);
        my $guarded = $before =~ /(?<!\w)if\s*\(\s*debug\s*\)\s*\z/;
        next if $done && $guarded;

        # « if » n'est valable qu'en début d'instruction, et sans « else » après
        my $prefix = '';
        if (!$guarded) {
            pos($m) = $i;
            if ($before =~ /(?:\A|[{};)]|\belse|\b(?:case\b[^;{}]*|default\s*):)\s*\z/
                && $m !~ /\G\s*;\s*else\b/) {
                $prefix = 'if (debug) ';
            }
            else { push @manual, "$rel:" . line_of($src, $start) }
        }

        my $new;
        if ($done) {
            next unless $prefix;
            $new = $prefix . substr($src, $start, $i - $start);
        }
        else {
            my $expr = substr($src, $arg, $i - 1 - $arg);
            $expr =~ s/,\s*wrapWidth\s*:\s*[\w.]+//;
            # AppLog().log attend du texte : on convertit les autres objets
            if ($expr !~ /^\s*r?['"]/) {
                $expr =~ s/^\s+|[\s,]+$//g;
                $expr = "'\${$expr}'";
            }
            $new = "$prefix$CALL$expr)";
        }
        push @edits, [$start, $i - $start, $new];
        pos($m) = $i;
    }

    my $out = $src;
    substr($out, $_->[0], $_->[1]) = $_->[2] for reverse @edits;

    # Affiche les lignes obtenues (numéro = ligne dans le fichier d'origine)
    my $shift = 0;
    for my $e (@edits) {
        my ($from, $len, $new) = @$e;
        my $pos = $from + $shift;
        my $bol = rindex($out, "\n", $pos - 1) + 1;
        $bol = 0 if $pos == 0;
        # Inclut le « if (debug) » placé sur une ligne précédente
        if (substr($out, 0, $pos) =~ /(?<!\w)if\s*\(\s*debug\s*\)\s*\z/) {
            my $if_at = $-[0];
            $bol = rindex($out, "\n", $if_at) + 1;
        }
        my $eol = index($out, "\n", $pos + length $new);
        $eol = length $out if $eol < 0;
        print "$rel:", line_of($src, $from), "\n",
              substr($out, $bol, $eol - $bol), "\n";
        $shift += length($new) - $len;
    }

    return unless @edits;
    $total += @edits;
    return if $dry;

    if (mask($out) =~ /^\s*part\s+of\b/m) {
        warn "$rel : fichier « part of », ajoutez l'import dans le fichier principal\n";
    }
    elsif ($out !~ /^import\s+['"][^'"]*app_log\.dart['"]/m) {
        $out =~ s/^(?=import\s)/$IMPORT\n/m
            or $out =~ s/^(library\b[^\n]*\n)/$1$IMPORT\n/m
            or $out = "$IMPORT\n$out";
    }

    if (!-e "$file.bak") {
        copy($file, "$file.bak") or do { warn "Backup impossible : $rel ($!)\n"; return };
    }
    open my $w, '>', $file or do { warn "Écriture impossible : $rel ($!)\n"; return };
    print {$w} $out;
    close $w;
    printf "%s : %d remplacement(s)\n", $rel, scalar @edits;
}

find({ wanted => sub { process_file($File::Find::name) }, no_chdir => 1 }, $LIB);

print "\nTotal : $total appel(s)", ($dry ? " (simulation)" : ""), "\n";
if (@manual) {
    print "\nSans « if (debug) » (à traiter à la main) :\n";
    print "  $_\n" for @manual;
}