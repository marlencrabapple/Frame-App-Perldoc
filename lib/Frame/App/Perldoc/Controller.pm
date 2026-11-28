use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Controller;

role Frame::App::Perldoc::Controller : does(Frame::Controller);

use v5.44;

use Text::Xslate;
use Const::Fast;

const our $xs => Text::Xslate->new( path => './view' );

# field $perlver :param;
field $uribase : param = '';

# method render( $template, $data, %opt ) {
#     my $currperl = $xs->render(
#         $template,
#         {
#             uribase  => $uribase,
#             currperl =>
#               { $self->stash->{perl}->version => $self->stash->{perl} },
#             perllist => $self->stash->{perllist},
#             %$data
#         }
#     );
# }
