package Desktop::KDEActivity::Util;

use 5.010001;
use strict 'subs', 'vars';
use warnings;
use Log::ger;

use Exporter qw(import);
use IPC::System::Options 'system', -log=>1;

# AUTHORITY
# DATE
# DIST
# VERSION

our @EXPORT_OK = qw(
                       get_current_kde_activity
                       set_current_kde_activity
                       list_kde_activities
               );

our %SPEC;

$SPEC{':package'} = {
    v => 1.1,
    summary => 'Utilities related to KDE Activities',
};

sub _list_kde_activities {
    my $which = shift;
    my %args = @_;

    system({capture_stdout => \my $stdout},
           "kactivities-cli", ($which eq 'list' ? ("--list-activities") : ('--current-activity')));
    return [500, "Can't run kactivities-cli"] if $?;
    my @rows;

    for my $line (split /^/m, $stdout) {
        my ($status, $guid, $name, $icon) = $line =~ /^\[(.+?)\] ([0-9a-f-]+) (.+?) \((.*?)\)/;
        push @rows, {
            is_running => ($status =~ /RUNNING|CURRENT/ ? 1:0),
            is_current => ($status =~ /CURRENT/ ? 1:0),
            guid => $guid,
            name => $name,
            icon => $icon,
        };
    }

    unless ($args{detail}) {
        @rows = map { $_->{name} } @rows;
    }

    return [200, "OK", \@rows];
}

$SPEC{list_kde_activities} = {
    v => 1.1,
    summary => "List all known KDE activities",
    args => {
        detail => {
            schema => 'bool*',
            cmdline_aliases => {l=>{}},
        },
    },
    deps => {
        prog => 'kactivities-cli',
    },
};
sub list_kde_activities {
    _list_kde_activities('list', @_);
}

$SPEC{get_current_kde_activity} = {
    v => 1.1,
    summary => "Return the name of the current KDE activity",
    args => {
        detail => {
            schema => 'bool*',
            cmdline_aliases => {l=>{}},
        },
        guid => {
            summary => 'Return the GUID instead of the name',
            schema => 'bool*',
        },
        name => {
            summary => 'Return the name instead of the GUID (the default behavior)',
            schema => 'bool*',
            default => 1,
        },
    },
    deps => {
        prog => 'kactivities-cli',
    },
    args_rels => {
        choose_one => [qw/guid name/],
    },
};
sub get_current_kde_activity {
    my %args = @_;
    my $detail = delete($args{detail});
    my $name = delete($args{name}) // 1;
    my $guid = delete($args{guid});

    my $res = _list_kde_activities('current', %args, detail=>1);

    return $res unless $res->[0] == 200;
    if ($detail) { [200, "OK", $res->[2][0]] }
    elsif ($guid) { [200, "OK", $res->[2][0]{guid}] }
    else { [200, "OK", $res->[2][0]{name}] }
}

my $_comp_kde_activity_name = sub {
    require Complete::Util;

    my %args = @_;
    my $word = $args{word};

    my $res = list_kde_activities(detail => 1);
    return unless $res->[0] == 200;

    Complete::Util::complete_array_elem(word => $word, array=>[ map { $_->{name} } @{$res->[2] }]);
};

$SPEC{set_current_kde_activity} = {
    v => 1.1,
    summary => 'Set KDE current activity',
    description => <<'MARKDOWN',

Features:
- Specifying activity by name (kactivities-cli wants GUID)
- Tab completion

MARKDOWN
    args => {
        name => {
            schema => 'str*',
            req => 1,
            pos => 0,
            completion => $_comp_kde_activity_name,
        },
        # TODO: guid as alternative way to specify the activity
    },
    deps => {
        prog => 'qdbus',
    },
};
sub set_current_kde_activity {
    my %args = @_;
    defined(my $name = $args{name}) or return [400, "Please specify name"];

    my $res = list_kde_activities(detail => 1);
    return $res unless $res->[0] == 200;

    my $guid;
    for my $row (@{ $res->[2] }) {
        do { $guid = $row->{guid}; last } if $row->{name} eq $name;
    }
    return [404, "Cannot find activity named '$name'"] unless $guid;

    system({capture_stdout => \my $dummy}, "qdbus", "org.kde.ActivityManager", "/ActivityManager/Activities", "SetCurrentActivity", $guid);
    return [500, "Can't run qdbus"] if $?;

    _push_activity_stack($name);
    [200];
}

1;
# ABSTRACT:

=head1 SYNOPSIS

=head1 DESCRIPTION

=head1 SEE ALSO
