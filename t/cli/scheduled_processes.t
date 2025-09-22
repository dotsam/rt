use strict;
use warnings;

use RT::Test tests => undef;

# Set up a basic queue for testing
my $queue = RT::Test->load_or_create_queue( Name => 'General' );
ok( $queue->Id, 'Created test queue' );

# Set up the root user with proper GECOS for rt-crontool
my $root = RT::Test->load_or_create_user( Name => 'root' );
$root->SetGecos( ( getpwuid($<) )[0] );
ok( $root->Id, 'Set up root user for CLI operations' );

# Create a test ticket for the search to find
my $test_ticket = RT::Ticket->new( RT->SystemUser );
my ( $ret, undef, $msg ) = $test_ticket->Create(
    Queue   => $queue,
    Subject => 'Original ticket for scheduled process test',
    Content => 'This ticket will be found by the scheduled process search.'
);
ok( $ret, "Created test ticket: $msg" );

# Create a simple test template for the scheduled process
my $template = RT::Template->new( RT->SystemUser );
( $ret, $msg ) = $template->Create(
    Name    => 'TestScheduledTemplate',
    Content => '===Create-Ticket: scheduled-test
Queue: General
Subject: Scheduled process test ticket
Content: A test ticket created by a scheduled process.
ENDOFCONTENT'
);
ok( $ret, "Created test template: $msg" );

# Create a scheduled process (crontool job) using RT::Attributes
# This simulates what the web UI would create
my $system_user = RT->SystemUser;
my $scheduled_process = RT::Attribute->new( $system_user );

my $current_time = time;
my ( $sec, $min, $hour, $mday, $mon, $year, $wday ) = localtime($current_time);
$min = sprintf("%02d", $min);
$hour = sprintf("%02d", $hour);

# Create a scheduled process that should run "now" (current minute/hour)
my $job_content = {
    SearchModule      => 'FromSQL',
    SearchModuleArg   => 'id = ' . $test_ticket->Id,  # Match our specific test ticket
    ConditionModule   => 'AnyTransaction',
    ActionModule      => 'CreateTickets',
    Template          => $template->Id,
    Transaction       => 'first',
    TransactionTypes  => 'all',
    ReloadTicket      => 0,
};

( $ret, $msg ) = $scheduled_process->Create(
    Object      => $system_user,
    Name        => 'Crontool',
    Description => 'Test scheduled process',
    Content     => $job_content,
    ContentType => 'storable',
);
ok( $ret, "Created scheduled process attribute: $msg" );

# Set the schedule to run at the current time
$scheduled_process->SetSubValues(
    Frequency   => 'daily',
    Minute      => $min,
    Hour        => $hour,
    Monday      => 1,
    Tuesday     => 1,
    Wednesday   => 1,
    Thursday    => 1,
    Friday      => 1,
    Saturday    => 1,
    Sunday      => 1,
    Disabled    => 0,
    Counter     => 0,
    Description => 'Test scheduled process for rt-run-scheduled-processes test',
);

# Count tickets before running the scheduled process
my $tickets_before = RT::Tickets->new( $system_user );
$tickets_before->UnLimit;
my $count_before = $tickets_before->Count;

# Run rt-run-scheduled-processes with --all flag to force execution
my $exit_code = system(
    "$RT::BinPath/rt-run-scheduled-processes",
    '--all',
    '--log=error'  # Reduce log noise during testing
);

is( $exit_code, 0, 'rt-run-scheduled-processes executed successfully' );

# Check that the scheduled process was executed
# We expect it to have created at least one new ticket
my $tickets_after = RT::Tickets->new( $system_user );
$tickets_after->UnLimit;
my $count_after = $tickets_after->Count;

cmp_ok( $count_after, '>', $count_before, 'Scheduled process created new tickets' );

# Test dryrun mode doesn't make changes
my $count_before_dryrun = $count_after;

$exit_code = system(
    "$RT::BinPath/rt-run-scheduled-processes",
    '--all',
    '--dryrun',
    '--log=error'
);

is( $exit_code, 0, 'rt-run-scheduled-processes dryrun executed successfully' );

my $tickets_after_dryrun = RT::Tickets->new( $system_user );
$tickets_after_dryrun->UnLimit;
my $count_after_dryrun = $tickets_after_dryrun->Count;

is( $count_after_dryrun, $count_before_dryrun, 'Dryrun mode did not create tickets' );

done_testing();
