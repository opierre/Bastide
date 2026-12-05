/// The properties feature's published entry point: the only file of
/// `features/properties/` that code outside it imports (see the architecture
/// skill).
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
