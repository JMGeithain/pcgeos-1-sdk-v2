package PCGEOS::Ensemble12::Icons;
use strict;
use warnings;
use Exporter 'import';
our @EXPORT_OK = qw(parse_art icon_variants);

# Application icon support for the Ensemble 1.2 profile.
#
# The format follows the moniker list used by working GeoWorks 1.x
# applications built with this SDK (reference: Johannes Moeller's
# geoworks-1-snake, which ships the same support as sdk-patch/
# icon-support.patch).  A GenApplication moniker list holds one text
# entry plus six graphic variants; each graphic variant lives in its
# own object resource as a single chunk (handle 0x22):
#
#   list entry type, width, height, kind
#   kind 'c' = 4-bit colour bitmap with 1-bit mask, 'm' = 1-bit mono
my @VARIANTS = (
    [0x20c6, 64, 40, 'c'],
    [0x20c1, 64, 40, 'm'],
    [0x10c6, 48, 30, 'c'],
    [0x10c1, 48, 30, 'm'],
    [0x20e1, 64, 18, 'm'],
    [0x10e1, 48, 14, 'm'],
);

# Icon art is a text grid.  '.' is transparent; the letters are EGA
# palette indexes: k0 b1 d2 c3 R4 m5 o6 l7 g8 B9 G10 C11 r12 M13 y14 w15.
my %COLOR = (
    k => 0,  b => 1,  d => 2,  c => 3,  R => 4,  m => 5,  o => 6,  l => 7,
    g => 8,  B => 9,  G => 10, C => 11, r => 12, M => 13, y => 14, w => 15,
);

sub parse_art {
    my ($text) = @_;
    my @rows = grep { length } map { s/\s+$//r } split /\n/, $text;
    die "Icon art needs 2..64 rows\n" if @rows < 2 || @rows > 64;
    my $width = length $rows[0];
    die "Icon art needs 2..64 columns\n" if $width < 2 || $width > 64;
    for my $row (@rows) {
        die "All icon art rows must have the same length\n"
            if length($row) != $width;
        for my $char (split //, $row) {
            die "Unknown icon art character '$char'\n"
                unless $char eq '.' || exists $COLOR{$char};
        }
    }
    return \@rows;
}

# Nearest-neighbour sample of the art grid at output pixel ($x,$y).
sub _sample {
    my ($art, $x, $y, $w, $h) = @_;
    my $row = int(($y + 0.5) * @$art / $h);
    my $col = int(($x + 0.5) * length($art->[0]) / $w);
    return substr($art->[$row], $col, 1);
}

# Bitmap rows are stored in runs of at most 128 bytes, each run
# prefixed with (length - 1).
sub _pack_row {
    my ($data) = @_;
    my $out = '';
    for (my $i = 0; $i < length $data; $i += 128) {
        my $n = length($data) - $i;
        $n = 128 if $n > 128;
        $out .= pack('C', $n - 1) . substr($data, $i, $n);
    }
    return $out;
}

sub _moniker {
    my ($art, $type, $w, $h, $kind) = @_;
    my $row_bytes = int(($w + 7) / 8);
    my $rows = '';
    for my $y (0 .. $h - 1) {
        if ($kind eq 'c') {
            my @mask = (0) x $row_bytes;
            my @nibbles;
            for my $x (0 .. $w - 1) {
                my $char = _sample($art, $x, $y, $w, $h);
                my $on = $char ne '.';
                $mask[int($x / 8)] |= 0x80 >> ($x % 8) if $on;
                push @nibbles, $on ? $COLOR{$char} : 0;
            }
            push @nibbles, 0 if @nibbles % 2;
            my $pixels = '';
            for (my $i = 0; $i < @nibbles; $i += 2) {
                $pixels .= pack('C', ($nibbles[$i] << 4) | $nibbles[$i + 1]);
            }
            $rows .= _pack_row(pack('C*', @mask)) . _pack_row($pixels);
        } else {
            my @bits = (0) x $row_bytes;
            for my $x (0 .. $w - 1) {
                my $char = _sample($art, $x, $y, $w, $h);
                my $black = $char =~ /^[gGdybR]$/
                    || ($char eq 'r' && ($x + $y) % 2 == 0);
                $bits[int($x / 8)] |= 0x80 >> ($x % 8) if $black;
            }
            $rows .= _pack_row(pack('C*', @bits));
        }
    }
    my $bitmap = pack('vvCC', $w, $h, 1, $kind eq 'c' ? 0x11 : 0) . $rows;
    return pack('CvCC', ($type & 0xff) & 0x7f, $w, $h, 0)
        . pack('Cv', 0x1a, length $bitmap) . $bitmap . "\0";
}

sub icon_variants {
    my ($art) = @_;
    return map { [$_->[0], _moniker($art, @$_)] } @VARIANTS;
}

1;
