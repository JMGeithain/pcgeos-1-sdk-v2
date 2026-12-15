use strict; use warnings; use Test::More; use FindBin;
use lib "$FindBin::Bin/../../tools/lib";
use PCGEOS::Ensemble12::Icons qw(parse_art icon_variants);
use PCGEOS::Ensemble12::Objects qw(build_objects icon_block);

# Test for the SDK features developed with the GeoWorks 1 applications:
# application icons, GEOS text
# in monikers, maximum view geometry and window hints.

sub word { unpack('v', substr($_[0], $_[1], 2)) }
sub chunks {
    my ($d) = @_; my %out;
    my ($table, $count) = (word($d, 2), word($d, 10));
    for (my $at = $table; $at < $table + 2 * $count; $at += 2) {
        my $p = word($d, $at);
        next if !$p || $p == 65535;
        $out{$at} = substr($d, $p, word($d, $p - 2) - 2);
    }
    return \%out;
}
sub dies_like {
    my ($code, $pattern, $name) = @_;
    ok(!eval { $code->(); 1 } && $@ =~ $pattern, $name);
}

my $art = parse_art("kk..\n.kk.\n..kk\n");
is(scalar @$art, 3, 'icon art rows parsed');
dies_like(sub { parse_art("kk\nk\n") }, qr/same length/, 'ragged icon art rejected');
dies_like(sub { parse_art("k?\nkk\n") }, qr/Unknown icon art/, 'unknown icon colour rejected');

my @variants = icon_variants($art);
is(scalar @variants, 6, 'six icon variants generated');
is_deeply([map { $_->[0] } @variants],
          [0x20c6, 0x20c1, 0x10c6, 0x10c1, 0x20e1, 0x10e1],
          'icon variant types in moniker-list order');
ok(length($variants[0][1]) > length($variants[1][1]),
   'colour variant carries mask and 4-bit pixels');

my $icon = icon_block(5, $variants[0][1]);
is(word($icon, 0), 5, 'icon block resource id');
is(word($icon, 4), 0xc000, 'icon block flags');
is(chunks($icon)->{0x22}, $variants[0][1], 'icon moniker at chunk 0x22');

my @entries = map { [$variants[$_][0], 5 + $_] } 0 .. $#variants;
my ($ui, $app) = build_objects("Squad Br\x9fcke", 'G1SQ',
    width => 640, height => 350,
    max_width => 2048, max_height => 1536,
    window_hint => [7, 2], icons => \@entries);
my ($u, $a) = (chunks($ui), chunks($app));

is_deeply([unpack('v4', substr($u->{0x28}, 0x32, 8))],
          [640, 350, 2048, 1536], 'view start and maximum geometry');
is(word($u->{0x24}, 0x18), 0x2a, 'primary points at window hint chunk');
is_deeply([unpack('v4', $u->{0x2a})], [0x4041, 8, 7, 2],
          'window hint chunk');
is(substr($u->{0x26}, 6), "Squad Br\x9fcke\0",
   'GEOS umlaut byte survives in text moniker');
is(word($a->{0x24}, 0x14), 0x2a, 'application moniker is the list chunk');
my @list = unpack('v*', $a->{0x2a});
is_deeply([@list[0 .. 2]], [0x1081, 0x26, 0x4000],
          'moniker list starts with the text entry');
is(scalar @list, 3 + 3 * 6, 'moniker list holds text plus six icons');
is_deeply([@list[3 .. 5]], [0x20c6, 0x22, 0x1005],
          'first icon entry points at resource 5 chunk 0x22');

dies_like(sub { build_objects('Test', 'TEST', max_width => 63) },
          qr/maximum view geometry/, 'too small maximum rejected');
dies_like(sub { build_objects('Test', 'TEST', window_hint => [65536]) },
          qr/window hint/, 'oversized window hint rejected');

done_testing;
