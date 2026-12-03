use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Controller;

role Frame::App::Perldoc::Controller : does(Frame::Controller) :
  does(Frame::App::Perldoc::Base);

use v5.44;

use Text::Xslate;
use Const::Fast;
use File::ShareDir;
use Path::Tiny;
use IO::Handle::Common;


const our $localview => path("./share/view");
const our $shareview =>
  path( File::ShareDir::dist_dir('Frame-App-Perldoc') . "./share/view" );

field $uribase : param = '';
field $distdir : reader;

ADJUST {
    $distdir =
      $ENV{SRVDIR_SHAREDIR} // $self->dev_mode
      ? './share'
      : File::ShareDir::dist_dir('WWW-srvpath')
};

method tx {
    state $tx //= Text::Xslate->new( path => "$distdir/view" );
    $tx;
}

method module_page( $name //= 'perl', @arg ) {

    # dmsg( $name, \@arg);
    my $req = $self->req;
    my $res = $req->new_response(200);

    my ($module) = $self->stash->{perl}->pod($name);
    return $self->render_404 unless $module;

    # dmsg($module);
    my $html = $module->pod_html( charset => $self->app->charset );

    # This isn't working when outside of render...
    # Text::Xslate::mark_raw( $$html{content} );

    $res->status(200);
    $res->content_type( 'text/html; charset=' . $self->app->charset . ';' );

    my $body = $self->to_html(
        'module.tx',
        {
            $module->info->%*,
            $module->meta->%*,
            mod => $module,
            html => {
                content => Text::Xslate::mark_raw( $$html{content} ),
                toc     => Text::Xslate::mark_raw( $$html{toc} )
            }
        }
    );

    $res->body($body);
    $res;
}

method perl_index_page {
    $self->module_page('perl');
}

method modlist_page {
    my $res = $self->req->new_response(200);

    my $content = $self->to_html(
        'modlist.tx',
        {
            title => (
                join ' ',
                ( 'Perl', $self->stash->{perl}->version, 'Module List' )
            ),
            modlist => [ $self->stash->{perl}->modlist->v ]
        }
    );

    $res->body($content);
    $res;
}

method to_html ( $template, $data, %opt ) {
my $perllist_grp_str = '('.(join '|', map { $_->version } $self->stash->{perllist}->@*).')';
const my $perllist_grp_ptn => qr/$perllist_grp_str/;
    $self->tx->render(
        $template,
        {
            config => $self->app->config,
            req      => $self->req,
            path_info_nover => ($self->req->path_info =~ s/^\/$perllist_grp_ptn\//\//rg),
            uribase  => $uribase,
            perl     => $self->stash->{perl},
            perllist => $self->stash->{perllist},
            %$data
        }
    );
}
