# shellcheck shell=bash
# Tests for laravel/scripts/check-unit-integration-group.sh and check-feature-suite-split.sh.

UNIT="$REPO_ROOT/laravel/scripts/check-unit-integration-group.sh"
SPLIT="$REPO_ROOT/laravel/scripts/check-feature-suite-split.sh"

db_test() { # <path> <attribute line or empty>
    write "$1" "<?php
namespace Tests\\Unit;

use Illuminate\\Foundation\\Testing\\RefreshDatabase;
use Tests\\TestCase;

$2
class $(basename "$1" .php) extends TestCase
{
    use RefreshDatabase;
}"
}

test_unit_passes_when_db_tests_are_tagged() {
    db_test tests/Unit/TaggedTest.php "#[Group('integration')]"
    write tests/Unit/PlainTest.php '<?php class PlainTest {}'
    out=$(bash "$UNIT" .)
    assert_contains "$out" "1 DB-bound Unit file(s)"
}

test_unit_fails_on_untagged_db_test() {
    db_test tests/Unit/UntaggedTest.php ""
    if out=$(bash "$UNIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "tests/Unit/UntaggedTest.php"
}

test_unit_ignores_trait_named_only_in_a_docblock() {
    write tests/Unit/DocTest.php '<?php
/**
 * Does not use RefreshDatabase.
 */
class DocTest {}'
    out=$(bash "$UNIT" .)
    assert_contains "$out" "0 DB-bound Unit file(s)"
}

test_unit_rejects_method_level_tag() {
    write tests/Unit/MethodTest.php "<?php
use Illuminate\\Foundation\\Testing\\RefreshDatabase;
class MethodTest
{
    use RefreshDatabase;

    #[Group('integration')]
    public function test_one() {}

    /**
     * @group integration
     */
    public function test_two() {}
}"
    if out=$(bash "$UNIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "tests/Unit/MethodTest.php"
}

test_unit_accepts_class_level_docblock_tag() {
    write tests/Unit/DocTagTest.php "<?php
use Illuminate\\Foundation\\Testing\\DatabaseTransactions;
/**
 * @group integration
 */
class DocTagTest
{
    use DatabaseTransactions;
}"
    bash "$UNIT" . >/dev/null
}

test_unit_passes_without_unit_directory() {
    out=$(bash "$UNIT" .)
    assert_contains "$out" "no tests/Unit directory"
}

phpunit_xml() { # <file> <shard body...>
    local file=$1; shift
    {
        echo '<phpunit><testsuites>'
        echo '<testsuite name="Unit"><directory>tests/Unit</directory></testsuite>'
        echo '<testsuite name="Feature"><directory>tests/Feature</directory></testsuite>'
        for s in "$@"; do echo "$s"; done
        echo '</testsuites></phpunit>'
    } >"$file"
}

feature_tree() {
    mkdir -p tests/Feature/Auth tests/Feature/Billing
    write tests/Feature/HealthTest.php '<?php'
}

test_split_passes_when_every_entry_is_in_one_shard() {
    feature_tree
    phpunit_xml phpunit.xml \
        '<testsuite name="Feature-A"><directory>tests/Feature/Auth</directory>' \
        '<file>tests/Feature/HealthTest.php</file></testsuite>' \
        '<testsuite name="Feature-B"><directory suffix="Test.php">./tests/Feature/Billing/</directory></testsuite>'
    out=$(bash "$SPLIT" .)
    assert_contains "$out" "3 entries, each in exactly one shard"
}

test_split_fails_on_unassigned_directory() {
    feature_tree
    phpunit_xml phpunit.xml \
        '<testsuite name="Feature-A"><directory>tests/Feature/Auth</directory><file>tests/Feature/HealthTest.php</file></testsuite>'
    if out=$(bash "$SPLIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "not assigned to any Feature-* shard"
    assert_contains "$out" "tests/Feature/Billing"
}

test_split_fails_on_entry_in_two_shards() {
    feature_tree
    phpunit_xml phpunit.xml \
        '<testsuite name="Feature-A"><directory>tests/Feature/Auth</directory><directory>tests/Feature/Billing</directory></testsuite>' \
        '<testsuite name="Feature-B"><directory>tests/Feature/Billing</directory><file>tests/Feature/HealthTest.php</file></testsuite>'
    if out=$(bash "$SPLIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "listed in more than one"
    assert_contains "$out" "tests/Feature/Billing"
}

test_split_fails_on_stale_shard_entry() {
    feature_tree
    phpunit_xml phpunit.xml \
        '<testsuite name="Feature-A"><directory>tests/Feature/Auth</directory><directory>tests/Feature/Billing</directory>' \
        '<file>tests/Feature/HealthTest.php</file><directory>tests/Feature/Gone</directory></testsuite>'
    if out=$(bash "$SPLIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "missing on disk"
    assert_contains "$out" "tests/Feature/Gone"
}

test_split_reads_phpunit_xml_dist_and_custom_prefix() {
    feature_tree
    phpunit_xml phpunit.xml.dist \
        '<testsuite name="Shard-1"><directory>tests/Feature/Auth</directory><directory>tests/Feature/Billing</directory>' \
        '<file>tests/Feature/HealthTest.php</file></testsuite>'
    out=$(SHARD_PREFIX=Shard- bash "$SPLIT" .)
    assert_contains "$out" "3 entries"
}

test_split_fails_without_shards() {
    feature_tree
    phpunit_xml phpunit.xml
    if out=$(bash "$SPLIT" . 2>&1); then fail "expected failure"; fi
    assert_contains "$out" "no <testsuite name=\"Feature-...\"> shards"
}
