use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Module::CPAN;

class Frame::App::Perldoc::Module::CPAN;

use utf8;
use v5.44;

field $remote;
field $local;
field $author;
field $modlist : reader;
field $dist;

use Path::Tiny;
use IO::Handle::Common;
use Frame::App::Perldoc::Module::Dist;

ADJUST : params (%param) { $self->scan_local( $param{local} ) if $param{local} }

  method scan_local ($rootdir) {
    my $visit = path($rootdir)->visit(
        sub ( $path, $state ) {
            if ( $path->is_file ) {
                my ( $distname, $version, $suffix ) = ( $path->basename =~
                      /^([a-z0-9_]+-?)+-([0-9_\.])(?:-([a-z0-9_]+))?.tar.gz$/ );
                dmsg $distname, $version, $suffix;
            }
        },
        { recurse => 1 }
    );
}
