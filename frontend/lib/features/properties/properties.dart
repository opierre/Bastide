/// What the properties feature publishes to the other features. Anything not
/// exported here is the feature's own (see `test/architecture_spec.dart`).
library;

export 'application/properties_controller.dart'
    show PropertiesState, propertiesControllerProvider;
export 'domain/property.dart' show Property, PropertyKind;
export 'presentation/property_form_modal.dart'
    show
        localizePropertyError,
        propertyKindLabel,
        showPropertyForm,
        showRevalueForm;
