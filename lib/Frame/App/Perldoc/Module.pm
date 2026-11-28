use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Perl::Module;

class Frame::App::Perldoc::Perl::Module : does(Frame::App::Perldoc::Base);

use utf8;
use v5.44;

use Path::Try;
use Syntax::Keyword::Dynamically;
use Module::Path;
use Module::Info;
use Pod::Simple::XHTML;
use Sublike::Extended;

field $path;
field $pod;
field $source;
field $html;
field $author;

ADJUST : params (%param) {
# lexicals 
};


extended method load :common ( : $name, : $distname = $name, %opt ) {
    $class->new(path => module_path( $distname // $name ))
}
