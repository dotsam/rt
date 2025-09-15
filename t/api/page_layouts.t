use strict;
use warnings;

use RT::Test tests => undef;

# Enable assets for testing
RT->Config->Set('EnableAssets', 1);

# Create two queues for testing
my $queue1 = RT::Test->load_or_create_queue(Name => 'TestQueue1');
my $queue2 = RT::Test->load_or_create_queue(Name => 'TestQueue2');

# Set up a test page layout with History configuration
my $layouts = RT->Config->Get('PageLayouts') || {};
$layouts->{'RT::Ticket'}{'Display'}{'TestLayout'} = [
    {
        'Configuration' => {
            'History' => {
                'TxnTypesFilter' => ['Comment', 'Correspond', 'Create']
            }
        },
        'Elements' => [['Basics', 'History', 'Times']],
        'Layout' => 'col-md-6',
        'Title' => 'Test layout with History config'
    },
    {
        'Elements' => [['Reminders', 'Links']],
        'Layout' => 'col-md-6',
        'Title' => 'Test layout without config'
    }
];

# Also add a simple layout structure for testing
$layouts->{'RT::Ticket'}{'Display'}{'SimpleLayout'} = [
    'Basics',
    'History',
    'Times'
];

my ($ret1, $update_msg1) = HTML::Mason::Commands::UpdateConfig(
    Name => 'PageLayouts',
    Value => $layouts,
    CurrentUser => RT->SystemUser
);
ok($ret1, "Updated PageLayouts config");

# Add mapping to use TestLayout for Queue1
my $mapping = RT->Config->Get('PageLayoutMapping') || {};
push @{ $mapping->{'RT::Ticket'}{'Display'} },
    {
        Type   => 'Queue',
        Layout => {
            $queue1->Name => 'TestLayout',
        }
    };

my ($ret2, $update_msg2) = HTML::Mason::Commands::UpdateConfig(
    Name => 'PageLayoutMapping',
    Value => $mapping,
    CurrentUser => RT->SystemUser
);
ok($ret2, "Updated PageLayoutMapping for queue mapping");

# Create test tickets
my $ticket1 = RT::Test->create_ticket(
    Queue   => $queue1->Name,
    Subject => 'Test ticket with History config',
);

my $ticket2 = RT::Test->create_ticket(
    Queue   => $queue2->Name,
    Subject => 'Test ticket without History config',
);

# Test GetPageLayoutConfiguration - basic functionality
{
    my $config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket1,
        Widget => 'History'
    );
    
    ok($config, "Got configuration for History widget");
    is_deeply($config, {
        'TxnTypesFilter' => ['Comment', 'Correspond', 'Create']
    }, "History configuration matches expected structure");
}

# Test with widget that doesn't exist in configuration
{
    my $no_config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket1,
        Widget => 'NonExistentWidget'
    );
    
    is($no_config, undef, "Returns undef for non-existent widget");
}

# Test with ticket that doesn't have History configuration
{
    my $no_config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket2,
        Widget => 'History'
    );
    
    is($no_config, undef, "Returns undef when widget has no configuration");
}

# Test with different page parameter
{
    my $display_config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket1,
        Widget => 'History',
        Page   => 'Display'
    );
    
    ok($display_config, "Got configuration with explicit page parameter");
}

# Test with invalid parameters
{
    my $invalid_config1 = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => undef,
        Widget => 'History'
    );
    
    is($invalid_config1, undef, "Returns undef with undefined object");

    my $invalid_config2 = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket1,
        Widget => undef
    );
    
    is($invalid_config2, undef, "Returns undef with undefined widget");
}

# Test with Asset objects
{
    # Create a catalog
    my $catalog = RT::Catalog->new(RT->SystemUser);
    my ($catalog_id, $catalog_msg) = $catalog->Create(
        Name => 'TestCatalog',
        Description => 'Test catalog for page layout configuration tests'
    );
    ok($catalog_id, "Created test catalog: $catalog_msg");

    # Set up asset page layout
    my $asset_layouts = RT->Config->Get('PageLayouts') || {};
    $asset_layouts->{'RT::Asset'}{'Display'}{'AssetTestLayout'} = [
        {
            'Configuration' => {
                'History' => {
                    'TxnTypesFilter' => ['Set', 'Create']
                }
            },
            'Elements' => [['Basics', 'History']],
            'Layout' => 'col-md-12',
            'Title' => 'Asset layout with History config'
        }
    ];
    
    my ($ret3, $update_msg3) = HTML::Mason::Commands::UpdateConfig(
        Name => 'PageLayouts',
        Value => $asset_layouts,
        CurrentUser => RT->SystemUser
    );
    ok($ret3, "Updated PageLayouts for assets");

    # Add asset mapping
    my $asset_mapping = RT->Config->Get('PageLayoutMapping') || {};
    push @{ $asset_mapping->{'RT::Asset'}{'Display'} },
        {
            Type   => 'Catalog',
            Layout => {
                $catalog->Name => 'AssetTestLayout',
            }
        };
    
    my ($ret4, $update_msg4) = HTML::Mason::Commands::UpdateConfig(
        Name => 'PageLayoutMapping',
        Value => $asset_mapping,
        CurrentUser => RT->SystemUser
    );
    ok($ret4, "Updated PageLayoutMapping for asset catalog mapping");

    # Create test asset
    my $asset = RT::Asset->new(RT->SystemUser);
    my ($asset_id, $asset_msg) = $asset->Create(
        Catalog => $catalog_id,
        Name    => 'Test Asset with History config',
    );
    ok($asset_id, "Created test asset: $asset_msg");

    # Test GetPageLayoutConfiguration with asset
    my $asset_config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $asset,
        Widget => 'History'
    );
    
    ok($asset_config, "Got configuration for History widget on asset");
    is_deeply($asset_config, {
        'TxnTypesFilter' => ['Set', 'Create']
    }, "Asset History configuration matches expected structure");
}

# Test nested Elements structure
{
    # Create a third queue for complex layout testing
    my $queue3 = RT::Test->load_or_create_queue(Name => 'TestQueue3');
    
    # Create a more complex layout structure
    my $complex_layouts = RT->Config->Get('PageLayouts') || {};
    $complex_layouts->{'RT::Ticket'}{'Display'}{'ComplexLayout'} = [
        {
            'Configuration' => {
                'History' => {
                    'TxnTypesFilter' => ['Comment', 'Create'],
                    'ShowHeaders' => 1
                }
            },
            'Elements' => [
                ['Basics', 'Times'],
                ['History', 'Links']
            ],
            'Layout' => 'col-md-6',
            'Title' => 'Complex layout'
        }
    ];
    
    my ($ret5, $update_msg5) = HTML::Mason::Commands::UpdateConfig(
        Name => 'PageLayouts',
        Value => $complex_layouts,
        CurrentUser => RT->SystemUser
    );
    ok($ret5, "Updated PageLayouts with complex structure");

    # Add mapping for complex layout specifically to Queue3
    my $complex_mapping = RT->Config->Get('PageLayoutMapping') || {};
    push @{ $complex_mapping->{'RT::Ticket'}{'Display'} },
        {
            Type   => 'Queue',
            Layout => {
                $queue3->Name => 'ComplexLayout'
            }
        };
    
    my ($ret6, $update_msg6) = HTML::Mason::Commands::UpdateConfig(
        Name => 'PageLayoutMapping',
        Value => $complex_mapping,
        CurrentUser => RT->SystemUser
    );
    ok($ret6, "Updated PageLayoutMapping for complex layout");

    # Create a ticket that will use the complex layout
    my $ticket3 = RT::Test->create_ticket(
        Queue   => $queue3->Name,
        Subject => 'Test ticket with complex layout',
    );

    my $complex_config = HTML::Mason::Commands::GetPageLayoutConfiguration(
        Object => $ticket3,
        Widget => 'History'
    );
    
    ok($complex_config, "Got configuration from complex layout");
    is_deeply($complex_config, {
        'TxnTypesFilter' => ['Comment', 'Create'],
        'ShowHeaders' => 1
    }, "Complex History configuration matches expected structure");
}

done_testing;
